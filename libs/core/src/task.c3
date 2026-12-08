// Background tasks: work runs on a worker thread and its result comes back to an entity as a message. Each task
// gets a thread of its own, or, once `start_task_pool` was called, waits for one of a fixed set of workers.
module qbui;
import qbui::message, qbui::entity, qbui::logging, std::thread, std::sort, std::collections::list;

<* A task started with `Handle.spawn`; the App keeps it until its result is delivered and its thread joined. *>
struct Task {
	Thread thread; // its own thread; unset when a pool worker runs it
	bool pooled;
	ThreadFn run; // runs the job
	void* job; // the job the worker runs, which holds the result; both come from App.allocator on the UI thread
	Envelope result; // its message points into the job once the worker is done
	sz size; // of the message
	ulong finished; // 0 while running, else the order it finished in; under App.task_lock
}

<* A task whose result goes as `envelope` (message not set yet); `Handle.spawn` starts it with `run_task`. *>
fn Task* new_task(App* self, Envelope envelope) @private {
	Task* task = alloc::new(self.allocator, Task, { .result = envelope });
	self.task_lock.@in_lock() {
		self.tasks.push(task);
	};
	return task;
}

<*
 Run `run` with the task's job, which hands its result to `finish_task`: on a pool worker when the pool is started,
 else on a thread of its own. When no thread can be started the task is dropped.
*>
fn void? run_task(App* self, Task* task, ThreadFn run) @private {
	task.run = run;
	if (self.task_workers.len) {
		task.pooled = true;
		self.task_lock.@in_lock() {
			self.task_queue.push(task);
			(void)self.task_ready.signal();
		};
		return;
	}
	if (catch err = task.thread.create(run, task.job)) {
		logging::error("cannot start a background task: %s", err);
		self.task_lock.@in_lock() {
			self.tasks.remove_item(task);
		};
		alloc::free(self.allocator, task.job);
		alloc::free(self.allocator, task);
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
		if (self.platform) self.platform.wake(); // wake only posts an event, so it takes no lock of the App
	};
}

<* Whether a task has finished and its result waits for the next frame. *>
fn bool task_done(App* self) @private {
	bool done;
	self.task_lock.@in_lock() {
		foreach (task : self.tasks) if (task.finished) done = true;
	};
	return done;
}

<* Queue the results of finished tasks in the order they finished, and join their threads. *>
fn void collect_tasks(App* self) @private {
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
		sort::quicksort(
			&done,
			fn int (Task* a, Task* b) => a.finished < b.finished ? -1 : (a.finished > b.finished ? 1 : 0)
		);

		foreach (task : done) {
			if (!task.pooled) (void)task.thread.join();
			Envelope e = task.result;
			e.msg = alloc::malloc(&self.message_arena, task.size);
			mem::copy(e.msg, task.result.msg, task.size);
			self.messages.push(e);
			alloc::free(self.allocator, task.job);
			alloc::free(self.allocator, task);
		}
	};
}

<*
 Start `workers` threads that run the tasks spawned from now on, in the order they were spawned; without a pool each
 task starts a thread of its own. Fails, after logging why, when a thread cannot be started; the pool is then not
 used.
 @require workers > 0 : "a pool needs a worker"
 @require !self.task_workers.len : "the pool is already started"
*>
fn void? App.start_task_pool(&self, int workers) {
	// a starting thread reads its Thread where `create` was called on it, so the array must not move
	self.task_workers = alloc::new_array(self.allocator, Thread, workers);
	foreach (i, &t : self.task_workers) {
		if (catch err = t.create(&pool_worker, self)) {
			logging::error("cannot start task pool worker %d of %d: %s", i + 1, workers, err);
			self.task_workers = self.task_workers[:i];
			stop_task_pool(self);
			return err~;
		}
	}
}

// Take queued tasks and run them until the pool stops; the tasks still queued then are left for end_tasks.
fn int pool_worker(void* arg) @private {
	App* app = arg;
	while (true) {
		Task* task;
		app.task_lock.@in_lock() {
			while (!app.task_queue.len() && !app.tasks_stopping) (void)app.task_ready.wait(&app.task_lock);
			if (!app.tasks_stopping) task = app.task_queue.pop_first()!!;
		};
		if (!task) return 0;
		task.run(task.job);
	}
}

// Let the workers finish the task they run and end; tasks still queued stay in task_queue.
fn void stop_task_pool(App* self) @private {
	self.task_lock.@in_lock() {
		self.tasks_stopping = true;
		(void)self.task_ready.broadcast();
	};
	foreach (t : self.task_workers) (void)t.join();
	alloc::free(self.allocator, self.task_workers.ptr);
	self.task_workers = { };
	self.tasks_stopping = false; // no worker is left to see it, and a pool started again must not stop at once
}

<*
 Wait for running tasks and drop the results not delivered and the tasks still queued for the pool; part of
 `App.free`.
*>
fn void end_tasks(App* self) @private {
	stop_task_pool(self);
	// no lock while joining: a worker takes it to finish
	foreach (task : self.tasks) if (!task.pooled) (void)task.thread.join();
	foreach (task : self.tasks) {
		alloc::free(self.allocator, task.job);
		alloc::free(self.allocator, task);
	}
	self.tasks.free();
	self.task_queue.free();
	(void)self.task_ready.destroy();
	self.task_lock.destroy();
}

<*
 Run `work(input)` on a worker thread and send its result as `envelope` says (its message not set), as
 `Handle.spawn` and `Cx.spawn` do. Fails, after logging why, when no thread can be started.
*>
macro void? App.spawn_work(&self, Envelope envelope, work, input) {
	var $Input = $Typeof(input);
	var $Msg = $Typeof(work(input));
	Task* task = new_task(self, envelope);
	task::Job{$Input, $Msg}* job = alloc::new(
		self.allocator,
		task::Job{$Input, $Msg},
		{ .app = self, .task = task, .work = work, .input = input }
	);
	task.job = job;
	return run_task(self, task, &task::run{$Input, $Msg});
}

<*
 Run `work(input)` on a worker thread and send its result to the update of the entity of this context, as
 `entity::current{T}(cx).spawn(cx, ...)` does. Fails, after logging why, when no thread can be started.
 @require self.app.entities.slots[self.entity].message == $Typeof(work(input))::typeid : "the entity's update takes another type"
*>
macro void? Cx.spawn(&self, work, input) {
	var $Msg = $Typeof(work(input));
	entity::Slot* slot = &self.app.entities.slots[self.entity];
	Envelope e = {
		.index = self.entity,
		.generation = slot.generation,
		.type = slot.value.type,
		.deliver = slot.update,
		.label = $Msg::name,
		.describe = &message::describe{$Msg, $Msg},
	};
	return self.app.spawn_work(e, work, input);
}

module qbui::task <Input, Msg>;
import qbui;

<* The first size of the temp allocator each task gets; it grows when the work needs more. *>
const sz TASK_TEMP_SIZE = 256 * 1024;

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

<*
 The thread function of a task: run the work and hand the result to the App, which frees the job. The work gets a
 temp allocator of its own (`tmem`, `@pool`), gone once it returns, so its result must not point into it.
*>
fn int run(void* arg) {
	Job* job = arg;
	@pool_init(mem, TASK_TEMP_SIZE) {
		job.result = job.work(job.input);
	};
	job.app.finish_task(job.task, &job.result, Msg::size);
	return 0;
}
