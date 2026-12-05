// Background tasks: work runs on a worker thread and its result comes back to an entity as a message.
module cubeui;
import cubeui::message, cubeui::logging, std::thread, std::sort, std::collections::list;

<* A task started with `Handle.spawn`; the App keeps it until its result is delivered and its thread joined. *>
struct Task {
	Thread thread;
	void* job; // the job the worker runs, which holds the result; both are allocated and freed on the UI thread
	Envelope result; // its message points into the job once the worker is done
	sz size; // of the message
	ulong finished; // 0 while running, else the order it finished in; under App.task_lock
}

<* A task whose result goes as `envelope` (message not set yet); `Handle.spawn` starts it with `run_task`. *>
fn Task* App.new_task(&self, Envelope envelope) {
	Task* task = mem::new(Task, { .result = envelope });
	self.task_lock.@in_lock() {
		self.tasks.push(task);
	};
	return task;
}

<* Start a thread running `run` with `job`, which hands its result to `finish_task`; on failure the task is dropped. *>
fn void? App.run_task(&self, Task* task, ThreadFn run, void* job) {
	if (catch err = task.thread.create(run, job)) {
		logging::error("cannot start a background task: %s", err);
		self.task_lock.@in_lock() {
			self.tasks.remove_item(task);
		};
		free(task.job);
		free(task);
		return err~;
	}
}

<*
 On the worker thread: hand the result `msg` (`size` bytes in the task's job) to the App and wake its run loop.
 The worker allocates and frees nothing: `mem` is per thread.
*>
fn void App.finish_task(&self, Task* task, void* msg, sz size) {
	self.task_lock.@in_lock() {
		task.result.msg = msg;
		task.size = size;
		task.finished = ++self.tasks_finished;
	};
	if (self.backend.ptr) self.backend.wake();
}

<* Whether a task has finished and its result waits for the next frame. *>
fn bool App.task_done(&self) {
	bool done;
	self.task_lock.@in_lock() {
		foreach (task : self.tasks) if (task.finished) done = true;
	};
	return done;
}

<* Queue the results of finished tasks in the order they finished, and join their threads. *>
fn void App.collect_tasks(&self) {
	@pool() {
		List{Task*} done;
		done.tinit();
		self.task_lock.@in_lock() {
			for (sz i = 0; i < self.tasks.len();) {
				if (!self.tasks[i].finished) {
					i++;
					continue;
				}
				done.push(self.tasks[i]);
				self.tasks.remove_at(i);
			}
		};
		sort::quicksort(&done, fn int (Task* a, Task* b) => a.finished < b.finished ? -1 : 1);

		foreach (task : done) {
			(void)task.thread.join();
			Envelope e = task.result;
			e.msg = alloc::malloc(&self.message_arena, task.size);
			mem::copy(e.msg, task.result.msg, task.size);
			self.messages.push(e);
			free(task.job);
			free(task);
		}
	};
}

<* Wait for every running task and drop the results not delivered; part of `App.free`. *>
fn void App.end_tasks(&self) {
	// no lock while joining: a worker takes it to finish
	foreach (task : self.tasks) (void)task.thread.join();
	foreach (task : self.tasks) {
		free(task.job);
		free(task);
	}
	self.tasks.free();
	self.task_lock.destroy();
}

module cubeui::task <Input, Msg>;
import cubeui;

<* Work for a worker thread: computes the message for the entity from `input`. *>
alias WorkFn = fn Msg(Input input);

<* What a worker thread needs: the work, its input, where the result goes, and room for it. *>
struct Job {
	App* app;
	Task* task;
	WorkFn work;
	Input input;
	Msg result;
}

<* The thread function of a task: run the work and hand the result to the App, which frees the job. *>
fn int run(void* arg) {
	Job* job = arg;
	job.result = job.work(job.input);
	job.app.finish_task(job.task, &job.result, Msg::size);
	return 0;
}
