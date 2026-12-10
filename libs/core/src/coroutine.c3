// Coroutines of entities: methods run as synx coroutines on the main thread, polled each frame with the App's time.
// They wait for workers and timers without blocking the window, and end when their entity is released.
module qbui;
import qbui::coroutines, qbui::work, synx, std::collections::list, std::thread;

struct EntityCoroutine @private {
	uint entity;
	uint generation;
	synx::Task{void} task;
}

<* A thread started by `qbui::work`; first in its job, which the App frees once it has joined the thread. *>
struct WorkThread {
	Thread thread;
	bool done; // under App.task_lock
}

fn void wake_for_coroutines(void* data) @private {
	App* app = data;
	app.task_lock.@in_lock() {
		if (app.platform) app.platform.wake(); // wake only posts an event
	};
}

<* Keep `job`, which starts with a WorkThread, until its thread is done and joined. *>
fn void add_work_thread(App* app, WorkThread* job) {
	app.work_threads.push(job);
}

<* On the work thread, as its last step: let the App join it and free its job. *>
fn void end_work_thread(App* app, WorkThread* job) {
	app.task_lock.@in_lock() {
		job.done = true;
	};
}

// Join the work threads that are done, or all of them, and free their jobs.
fn void join_work_threads(App* self, bool all) @private {
	for (sz i = 0; i < self.work_threads.len();) {
		WorkThread* job = self.work_threads[i];
		bool done = all;
		if (!done) self.task_lock.@in_lock() {
			done = job.done;
		};
		if (!done) {
			i++;
			continue;
		}
		(void)job.thread.join();
		alloc::free(self.allocator, job);
		self.work_threads.remove_at(i);
	}
}

fn void poll_coroutines(App* self) @private {
	join_work_threads(self, false);
	self.coroutines_due = self.coroutines.poll(self.time);
	for (sz i = 0; i < self.entity_coroutines.len();) {
		if (self.entity_coroutines[i].task.done()) {
			self.entity_coroutines.remove_at(i);
		} else {
			i++;
		}
	}
}

<*
 Release the coroutine of `task` with the entity at `entity`, as `cx.go` does: it is cancelled and run to its end before
 that entity is freed. For the core's generic parts, such as resources that load on coroutines.
*>
fn void adopt_coroutine(App* app, uint entity, synx::Task{void} task) {
	app.entity_coroutines.push({ entity, app.entities.slots[entity].generation, task });
}

// Before the entity at `index` is freed: cancel its coroutines and run them to their end, so none touches it after.
fn void end_entity_coroutines(void* data, uint index) @private {
	App* app = data;
	uint generation = app.entities.slots[index].generation;
	for (sz i = 0; i < app.entity_coroutines.len();) {
		EntityCoroutine c = app.entity_coroutines[i];
		if (c.entity != index || c.generation != generation) {
			i++;
			continue;
		}
		app.entity_coroutines.remove_at(i);
		c.task.finish();
		assert(c.task.done(), "a coroutine is still running while its entity is released; it must not release it");
		i = 0; // finishing it may have released other entities, and moved the list
	}
}

<*
 Run `fn void? Type.method(&self, Cx* cx)` of the entity of this context as a coroutine on the main thread, from the
 next frame. It may wait with `synx::sleep`, on the App's time, with `qbui::work` for a worker thread's result, and
 with the other waits of synx, and goes on in a later frame without blocking the window; what it sets through `cx`
 renders in that frame. When the entity is released its waits return CANCELLED and it is run to its end then, before
 the entity is freed, so nothing it waited for comes back to it. Returns its task, to cancel it.
*>
macro synx::Task{void}? Cx.go(&self, method) {
	var $Type = $Typefrom($Typeof(method)::params[0].type.inner);
	assert(self.app.entities.slots[self.entity].value.type
		== $Type::typeid, "a coroutine of %s in the Cx of another type", $Type::name);
	return coroutines::start{$Type}(self.app, self.entity, method);
}

<*
 In a coroutine of the App: run `work(input)` on a thread of its own and wait for its result, while the other
 coroutines and the window go on: `int n = qbui::work(&count_lines, path)!;`. `work` is `fn Value(Input)`, gets a copy
 of `input` and a temp allocator of its own, and must not touch the App or its entities. CANCELLED when the coroutine is
 cancelled first: the work then finishes on its own and its result is dropped; the App waits for it when it is freed.
 NOT_IN_COROUTINE outside a coroutine of an App. Waiting for a child process's output is work too: run it there and
 return what it wrote.
*>
macro work(work, input) {
	var $Value = $Typeof(work(input));
	return work::run{$Value, $Typeof(input)}(qbui::coroutine_app()!, work, input);
}

<* The App whose coroutine is running on this thread; NOT_IN_COROUTINE when none is. *>
fn App*? coroutine_app() {
	synx::Scheduler* s = synx::scheduler()!;
	if (s.wake != &wake_for_coroutines) return synx::NOT_IN_COROUTINE~;
	return (App*)s.wake_data;
}

module qbui::coroutines <Type>;
import qbui, qbui::entity, synx;

<* A method of `Type` run as a coroutine. *>
alias Method = fn void?(Type*, Cx*);

<* What a coroutine started by `cx.go` runs: the method and the entity it belongs to. *>
struct Call {
	App* app;
	uint entity;
	uint generation;
	Method method;
}

<* The body of a coroutine started by `cx.go`: the method with a context of its entity. *>
fn void? run(Call call) {
	entity::Slot* slot = &call.app.entities.slots[call.entity];
	if (!slot.live || slot.generation != call.generation) return qbui::STALE_HANDLE~;
	Cx cx = { .app = call.app, .entity = call.entity, .elements = &call.app.message_arena };
	return call.method((Type*)slot.value.ptr, &cx);
}

<* Start `method` of the entity at `entity` as a coroutine of the App, ended with that entity. *>
fn synx::Task{void}? start(App* app, uint entity, Method method) {
	uint generation = app.entities.slots[entity].generation;
	synx::Task{void} task = app.coroutines.go(&run, (Call) { app, entity, generation, method })!;
	qbui::adopt_coroutine(app, entity, task);
	return task;
}

module qbui::work <Value, Input>;
import qbui, synx, std::thread;

<* The first size of the temp allocator of a work thread, as a task's; it grows when the work needs more. *>
const sz TEMP_SIZE = 256 * 1024;

<* Work for a thread, with the promise its result completes. *>
alias WorkFn = fn Value(Input);

<* What a work thread gets, from the App's allocator; the App frees it once it has joined the thread. *>
struct Job {
	WorkThread head; // first, so the App frees the job through it
	App* app;
	WorkFn work;
	Input input;
	synx::Promise{Value} promise;
}

<* The work thread: run the work with a temp allocator of its own and complete the promise. *>
fn int run_job(void* arg) {
	Job* job = arg;
	Value result;
	@pool_init(mem, TEMP_SIZE) {
		result = job.work(job.input);
	};
	job.promise.complete(result);
	qbui::end_work_thread(job.app, &job.head);
	return 0;
}

<* Run `work(input)` on a thread of its own and wait for its result; see `qbui::work`. *>
fn Value? run(App* app, WorkFn work, Input input) {
	synx::Promise{Value} promise;
	synx::Future{Value} future = synx::future(&promise)!;
	Job* job = alloc::new(app.allocator, Job, { .app = app, .work = work, .input = input, .promise = promise });
	// the thread reads its Thread where `create` was called on it, so it lives in the job, not on this stack
	if (catch err = job.head.thread.create(&run_job, job)) {
		alloc::free(app.allocator, job);
		promise.complete({ }); // nobody completes it now: take it, so its cell goes back
		(void)future.await();
		return err~;
	}
	qbui::add_work_thread(app, &job.head);
	return future.await();
}
