// The scheduler: the coroutines of one thread, which run in the order they became ready each time the host polls.
// A coroutine never leaves its thread, so nothing here is locked but the inbox of promises completed elsewhere.
module synx;
import std::collections::list, std::thread, std::time;

// c3fmt off
<* What a wait returns in a coroutine that was cancelled: return it, so its defers run. *>
excuse CANCELLED;
<* A task handle whose coroutine ended and was given back, or a scheduler that stopped. *>
excuse STALE_TASK;
<* A call that waits or starts a child, made outside a coroutine. *>
excuse NOT_IN_COROUTINE;
<* What a wait returns in the body of a `@timeout` that ran late. *>
excuse TIMED_OUT;
<* A send on a closed channel, or a receive on a closed channel with nothing left. *>
excuse CLOSED;
// c3fmt on

<* Called from any thread when a promise was completed, so the host polls soon; given `wake_data`. *>
alias WakeFn = fn void(void* data);

<* What `poll` returns when no timer is waiting. *>
const Duration NEVER = (Duration)long::max;

enum CoState : char @private {
	FREE,
	READY,
	RUNNING,
	WAITING,
	DONE,
}

// Runs a coroutine's function with the argument in `block`, leaving the result there; a fault goes to `failed`.
alias BodyFn @private = fn void(void* block, fault* failed);

struct Coroutine @private {
	Fiber fiber;
	Scheduler* scheduler;
	BodyFn body;
	void* block; // the function, its argument and its result, at the top of its stack
	uint index;
	uint generation;
	CoState state;
	uint parent; // 0: the scheduler owns it
	uint first_child; // started and not given back, ended or not
	uint next_sibling;
	uint children; // started and not ended
	uint awaiter; // a coroutine waiting for it to end
	uint awaiter_generation;
	uint awaiter_seq;
	uint wait_seq; // counts its waits: a wake for an older one is ignored
	fault interrupt; // what its waits return: CANCELLED, TIMED_OUT or a child's fault
	fault child_failed; // the first fault a child ended with, which it ends with too
	fault failed; // what it ended with
	Duration deadline; // of its innermost `@timeout`; NEVER = none
	bool ending; // its function returned and it waits for its children, which nothing interrupts
	bool keep; // owned by the scheduler and kept after it ends, for its result
}

struct Ready @private {
	uint index;
	uint generation;
	uint seq;
}

struct Timer @private {
	Duration at;
	uint index;
	uint generation;
	uint seq;
	bool deadline; // a `@timeout` running late, not a sleep ending
}

<*
 The coroutines of one thread. A host makes it with `init`, starts coroutines with `go`, and calls `poll` with the
 time from its loop; `free` cancels what is left and waits for it. It must not move in memory once it has coroutines.
*>
struct Scheduler {
	Allocator allocator;
	WakeFn wake;
	void* wake_data;
	List{Coroutine*} slots; // [0] is no coroutine
	List{uint} free_slots;
	List{Stack} stacks; // stacks of DEFAULT_STACK bytes whose coroutines were given back
	List{Ready} ready;
	List{Ready} running_batch;
	List{Timer} timers;
	Duration now;
	uint running; // the coroutine running, 0 = none
	Mutex inbox_lock; // guards `cells` and `inbox`, which promises on other threads touch
	List{FutureCell} cells; // [0] is no cell
	List{uint} free_cells;
	List{uint} inbox; // cells completed since the last poll
}

tlocal Scheduler* current_scheduler @private;

<*
 Make an empty scheduler. `wake(wake_data)` is called from the thread that completes a promise; `allocator` holds the
 scheduler's lists, while stacks come from the system.
*>
fn void Scheduler.init(&self, WakeFn wake = null, void* wake_data = null, Allocator allocator = mem) {
	*self = { .allocator = allocator, .wake = wake, .wake_data = wake_data };
	self.slots.init(allocator);
	self.slots.push(null);
	self.free_slots.init(allocator);
	self.stacks.init(allocator);
	self.ready.init(allocator);
	self.running_batch.init(allocator);
	self.timers.init(allocator);
	// other threads grow these under `inbox_lock`, so they come from the libc allocator, which any thread may use
	self.cells.init(&allocators::LIBC_ALLOCATOR);
	self.cells.push({ });
	self.free_cells.init(&allocators::LIBC_ALLOCATOR);
	self.inbox.init(&allocators::LIBC_ALLOCATOR);
	self.inbox_lock.init()!!;
}

<*
 Run every coroutine that is ready at `now`: those whose timer is due, whose promise was completed, or that were made
 ready since the last poll, in the order they became ready. Coroutines made ready during the call wait for the next.
 Returns when the next timer is due, NEVER when none is.
*>
fn Duration Scheduler.poll(&self, Duration now) {
	Scheduler* outer = current_scheduler;
	current_scheduler = self;
	defer current_scheduler = outer;
	self.now = now;
	fire_timers(self);
	take_inbox(self);

	List{Ready} batch = self.ready;
	self.ready = self.running_batch;
	self.running_batch = batch;
	foreach (r : batch) resume(self, r);
	self.running_batch.clear();
	return next_timer(self);
}

<* Whether a coroutine is ready, so `poll` has something to run now. *>
fn bool Scheduler.has_ready(&self) => self.ready.len() > 0;

<* Whether a coroutine is ready or a promise was completed, from any thread: `poll` has something to do now. *>
fn bool Scheduler.pending(&self) {
	if (self.ready.len()) return true;
	self.inbox_lock.lock();
	defer self.inbox_lock.unlock();
	return self.inbox.len() > 0;
}

<* Whether any coroutine has not ended. *>
fn bool Scheduler.busy(&self) {
	foreach (co : self.slots) {
		if (co && co.state != FREE && co.state != DONE) return true;
	}
	return false;
}

<*
 Cancel every coroutine, run them until they have returned, and give back their stacks and the scheduler's memory.
 Time stands still meanwhile: a coroutine that waits for a timer after it was cancelled is not run again.
*>
fn void Scheduler.free(&self) {
	foreach (co : self.slots) {
		if (co && co.state != FREE && co.state != DONE) cancel_with(co, CANCELLED);
	}
	// shortcut: a coroutine that ignores CANCELLED and waits again is left suspended; its stack is freed with it
	for (int round = 0; round < 1000 && self.ready.len(); round++) self.poll(self.now);
	foreach (co : self.slots) {
		if (!co) continue;
		if (co.state != FREE) co.fiber.free();
		alloc::free(self.allocator, co);
	}
	foreach (&stack : self.stacks) stack.free();
	foreach (&cell : self.cells) drop_cell_value(cell);
	self.slots.free();
	self.free_slots.free();
	self.stacks.free();
	self.ready.free();
	self.running_batch.free();
	self.timers.free();
	self.cells.free();
	self.free_cells.free();
	self.inbox.free();
	(void)self.inbox_lock.destroy();
}

fn void resume(Scheduler* self, Ready r) @private {
	Coroutine* co = self.slots[r.index];
	if (!co || co.generation != r.generation || co.state != READY || co.wait_seq != r.seq) return;
	co.state = RUNNING;
	uint outer = self.running; // a coroutine that finishes a task resumes it from its own stack
	self.running = co.index;
	co.fiber.resume();
	self.running = outer;
	if (co.fiber.done) {
		co.state = DONE;
		// one the scheduler owns is given back here, unless a coroutine awaits it and takes its result
		if (!co.parent && !co.keep && !@ok(awaiter_of(co))) give_back(self, co);
	}
}

fn void fire_timers(Scheduler* self) @private {
	for (sz i = 0; i < self.timers.len();) {
		Timer t = self.timers[i];
		if (t.at > self.now) {
			i++;
			continue;
		}
		self.timers.remove_at(i);
		Coroutine* co = self.slots[t.index];
		if (!co || co.generation != t.generation) continue;
		if (!t.deadline) {
			make_ready(co, t.seq);
		} else if (co.deadline == t.at && co.state != DONE) {
			if (!co.interrupt) co.interrupt = TIMED_OUT;
			if (co.state == WAITING && !co.ending) make_ready(co, co.wait_seq);
		}
	}
}

fn Duration next_timer(Scheduler* self) @private {
	Duration next = NEVER;
	foreach (t : self.timers) {
		if (t.at < next) next = t.at;
	}
	return next;
}

<* A new coroutine, ready to run `body` on its own stack, with `block_size` bytes for it at the stack's top. *>
fn Coroutine*? start_coroutine(
	Scheduler* self,
	BodyFn body,
	sz block_size,
	sz stack_size,
	uint parent,
	bool keep
) @private {
	Stack stack;
	if (stack_size == DEFAULT_STACK && self.stacks.len()) {
		stack = self.stacks.pop()!!;
	} else {
		stack = stack_new(stack_size)!;
	}
	uint index;
	if (try free = self.free_slots.pop()) {
		index = free;
	} else {
		index = (uint)self.slots.len();
		self.slots.push(alloc::new(self.allocator, Coroutine));
	}
	Coroutine* co = self.slots[index];
	*co = {
		.scheduler = self,
		.body = body,
		.index = index,
		.generation = co.generation,
		.state = READY,
		.parent = parent,
		.keep = keep,
		.deadline = NEVER,
	};
	co.fiber.start(stack, &coroutine_main, co, block_size);
	co.block = co.fiber.reserved();
	if (parent) {
		Coroutine* p = self.slots[parent];
		co.next_sibling = p.first_child;
		p.first_child = index;
		p.children++;
	}
	self.ready.push({ index, co.generation, 0 });
	return co;
}

<* Give an ended coroutine's slot and stack back, unlinked from its parent; its handles become stale. *>
fn void give_back(Scheduler* self, Coroutine* co) @private {
	if (co.parent) {
		Coroutine* p = self.slots[co.parent];
		uint* at = &p.first_child;
		while (*at) {
			if (*at == co.index) {
				*at = co.next_sibling;
				break;
			}
			at = &self.slots[*at].next_sibling;
		}
	}
	if (co.fiber.stack.size == DEFAULT_STACK) {
		self.stacks.push(co.fiber.stack);
	} else {
		co.fiber.stack.free();
	}
	uint index = co.index;
	*co = { .generation = co.generation + 1, .state = FREE };
	self.free_slots.push(index);
}

<* The coroutine of `index` and `generation`, if it has not been given back. *>
fn Coroutine*? find_coroutine(Scheduler* self, uint index, uint generation) @private {
	if (index == 0 || index >= self.slots.len()) return STALE_TASK~;
	Coroutine* co = self.slots[index];
	if (co.generation != generation || co.state == FREE) return STALE_TASK~;
	return co;
}

fn void coroutine_main(void* arg) @private {
	Coroutine* co = arg;
	co.body(co.block, &co.failed);
	end(co);
}

// Runs on the ending coroutine's stack: waits for its children, then tells its awaiter and parent.
fn void end(Coroutine* co) @private {
	Scheduler* s = co.scheduler;
	if (co.failed) cancel_children(co, CANCELLED);
	co.ending = true;
	while (co.children) {
		begin_wait(co);
		(void)suspend(co, cancellable: false);
	}
	if (!co.failed) co.failed = co.child_failed;
	while (co.first_child) give_back(s, s.slots[co.first_child]);
	co.state = DONE;

	if (try a = awaiter_of(co)) make_ready(a, co.awaiter_seq);
	if (!co.parent) return;
	Coroutine* p = s.slots[co.parent];
	p.children--;
	if (co.failed && co.failed != CANCELLED && !p.child_failed) {
		// a child's fault cancels its siblings and reaches the parent, awaited or not
		p.child_failed = co.failed;
		if (!p.interrupt) p.interrupt = co.failed;
		cancel_children(p, CANCELLED);
		if (p.state == WAITING && !p.ending) make_ready(p, p.wait_seq);
	}
	if (p.ending && !p.children) make_ready(p, p.wait_seq);
}

<* The coroutine that awaits `co`, if it is still the one that began the wait. *>
fn Coroutine*? awaiter_of(Coroutine* co) @private {
	if (!co.awaiter) return NOT_IN_COROUTINE~;
	Coroutine* a = co.scheduler.slots[co.awaiter];
	if (!a || a.generation != co.awaiter_generation) return NOT_IN_COROUTINE~;
	return a;
}

<* Start a new wait of the running coroutine; what wakes it passes the number back to `make_ready`. *>
fn uint begin_wait(Coroutine* co) @private => ++co.wait_seq;

<* Suspend `co` until a `make_ready` for its current wait; what interrupts it, unless `cancellable` is false. *>
fn void? suspend(Coroutine* co, bool cancellable = true) @private {
	if (cancellable && co.interrupt) return co.interrupt~;
	co.state = WAITING;
	co.fiber.suspend();
	if (cancellable && co.interrupt) return co.interrupt~;
}

<* Make `co` ready, if it still waits in wait `seq`. *>
fn void make_ready(Coroutine* co, uint seq) @private {
	if (co.state != WAITING || co.wait_seq != seq) return;
	co.state = READY;
	co.scheduler.ready.push({ co.index, co.generation, seq });
}

fn void cancel_with(Coroutine* co, fault why) @private {
	if (co.state == DONE || co.state == FREE) return;
	if (!co.interrupt) co.interrupt = why;
	cancel_children(co, CANCELLED);
	if (co.state == WAITING && !co.ending) make_ready(co, co.wait_seq);
}

fn void cancel_children(Coroutine* co, fault why) @private {
	Scheduler* s = co.scheduler;
	for (uint c = co.first_child; c; c = s.slots[c].next_sibling) cancel_with(s.slots[c], why);
}

<* The coroutine running on this thread. *>
fn Coroutine*? running() @private {
	Scheduler* s = current_scheduler;
	if (!s || !s.running) return NOT_IN_COROUTINE~;
	return s.slots[s.running];
}

<* Whether the caller runs in a coroutine. *>
fn bool in_coroutine() => current_scheduler && current_scheduler.running;

<* The scheduler of the coroutine running on this thread. *>
fn Scheduler*? scheduler() => running()!.scheduler;

<* The time the host gave the running scheduler's last `poll`. *>
fn Duration? now() => running()!.scheduler.now;

<*
 Let the other ready coroutines run before this one goes on, in the next poll; a loop without waits calls it so it
 can be cancelled.
*>
fn void? yield() {
	Coroutine* co = running()!;
	if (co.interrupt) return co.interrupt~;
	uint seq = begin_wait(co);
	co.state = READY;
	co.scheduler.ready.push({ co.index, co.generation, seq });
	co.fiber.suspend();
	if (co.interrupt) return co.interrupt~;
}

<* Wait until the scheduler's time has moved `d` on. *>
fn void? sleep(Duration d) {
	Coroutine* co = running()!;
	if (co.interrupt) return co.interrupt~;
	Scheduler* s = co.scheduler;
	uint seq = begin_wait(co);
	// shortcut: a sleep ended early leaves its timer until it is due; index the timers when many sleeps are cut short
	s.timers.push({ s.now + d, co.index, co.generation, seq, false });
	suspend(co)!;
}

<*
 Run the body; if it is still running `d` after it started, its waits return TIMED_OUT from then on, so a body that
 passes faults on ends: `synx::@timeout(2 * time::SEC) { reply = fetch()!; }!;`. The call returns TIMED_OUT when the
 time ran out, NOT_IN_COROUTINE outside a coroutine.
*>
macro void? @timeout(Duration d; @body) {
	Coroutine* co = running()!;
	Scheduler* s = co.scheduler;
	Duration outer = co.deadline;
	Duration at = s.now + d;
	if (at < outer) {
		co.deadline = at;
		s.timers.push({ at, co.index, co.generation, 0, true });
	}
	defer {
		co.deadline = outer;
		// its own time ran out, not an outer one's, nor a child's that failed with TIMED_OUT
		if (co.interrupt == TIMED_OUT && s.now < outer && co.child_failed != TIMED_OUT) co.interrupt = { };
	}
	@body();
	if (co.interrupt == TIMED_OUT) return TIMED_OUT~;
}

// A coroutine of `co`'s tree that is ready to run.
fn Coroutine*? ready_in(Scheduler* s, Coroutine* co) @private {
	if (co.state == READY) return co;
	for (uint c = co.first_child; c; c = s.slots[c].next_sibling) {
		if (try found = ready_in(s, s.slots[c])) return found;
	}
	return NOT_IN_COROUTINE~;
}
