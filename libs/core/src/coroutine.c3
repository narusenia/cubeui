// Coroutines of entities: methods run as synx coroutines on the main thread, polled each frame with the App's time.
// They wait for workers and timers without blocking the window, and end when their entity is released.
module qbui;
import qbui::coroutines, qbui::work, synx, std::collections::list;

struct EntityCoroutine @private {
	uint entity;
	uint generation;
	synx::Task{void} task;
}

fn void wake_for_coroutines(void* data) @private {
	App* app = data;
	if (app.platform) app.platform.wake(); // wake only posts an event
}

fn void poll_coroutines(App* self) @private {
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
 In a coroutine: run `work(input)` on a thread of its own and wait for its result, while the other coroutines and the
 window go on: `int n = qbui::work(&count_lines, path)!;`. `work` is `fn Value(Input)`, gets a copy of `input` and must
 not touch the App or its entities. CANCELLED when the coroutine is cancelled first: the work then finishes on its own
 and its result is dropped. Waiting for a child process's output is work too: run it there and return what it wrote.
*>
macro work(work, input) {
	var $Value = $Typeof(work(input));
	return work::run{$Value, $Typeof(input)}(work, input);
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
import synx, std::thread, std::core::mem::allocators;

<* Work for a thread, with the promise its result completes. *>
alias WorkFn = fn Value(Input);

<* What a work thread gets; from the libc allocator, which it frees. *>
struct Job {
	WorkFn work;
	Input input;
	synx::Promise{Value} promise;
}

<* The work thread: run the work and complete the promise. *>
fn int run_job(void* arg) {
	Job* job = arg;
	job.promise.complete(job.work(job.input));
	alloc::free(&allocators::LIBC_ALLOCATOR, job);
	return 0;
}

<* Run `work(input)` on a thread of its own and wait for its result; see `qbui::work`. *>
fn Value? run(WorkFn work, Input input) {
	synx::Promise{Value} promise;
	synx::Future{Value} future = synx::future(&promise)!;
	Job* job = alloc::new(&allocators::LIBC_ALLOCATOR, Job, { work, input, promise });
	Thread thread;
	if (catch err = thread.create(&run_job, job)) {
		alloc::free(&allocators::LIBC_ALLOCATOR, job);
		return err~;
	}
	(void)thread.detach();
	return future.await();
}
