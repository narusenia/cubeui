// Tasks: starting coroutines, waiting for them, and their handles.
module synx;

<*
 Start `f(arg)` as a child of the running coroutine, on a stack of `stack` bytes: `Task{int} t = synx::go(&count, 3)!;`.
 `f` is `fn Value? f(Argument)`; `arg` is copied onto the child's stack, so several values go in a struct. The child
 never outlives its parent. NOT_IN_COROUTINE outside a coroutine; the host starts coroutines with `Scheduler.go`.
*>
macro go(f, arg, sz stack = DEFAULT_STACK) {
	var $Value = $Typefrom($Typeof(f)::returns.inner);
	var $Argument = $Typefrom($Typeof(f)::params[0].type);
	Coroutine* parent = running()!;
	return launch{$Value, $Argument}(parent.scheduler, f, arg, stack, parent.index, false);
}

<*
 Start `f(arg)` owned by the scheduler of the running coroutine instead of by it: it may outlive it, is cancelled when
 the scheduler is freed, and its result and fault are dropped. NOT_IN_COROUTINE outside a coroutine.
*>
macro void? detach(f, arg, sz stack = DEFAULT_STACK) {
	var $Value = $Typefrom($Typeof(f)::returns.inner);
	var $Argument = $Typefrom($Typeof(f)::params[0].type);
	Scheduler* s = running()!.scheduler;
	launch{$Value, $Argument}(s, f, arg, stack, 0, false)!;
}

<*
 Start `f(arg)` from the host, owned by the scheduler: it runs at the next `poll`, and its result and fault are dropped.
 The handle can cancel it, and tells when it has ended.
*>
macro Scheduler.go(&self, f, arg, sz stack = DEFAULT_STACK) {
	var $Value = $Typefrom($Typeof(f)::returns.inner);
	var $Argument = $Typefrom($Typeof(f)::params[0].type);
	return launch{$Value, $Argument}(self, f, arg, stack, 0, false);
}

<*
 Wait for every task, which must be children of the running coroutine, to end; the first fault among them. A child's
 fault has cancelled its siblings already.
*>
macro void? all(...) {
	fault first;
	$for var $i = 0; $i < $vacount; $i++:
		if (catch err = $vaarg[$i].await()) {
			if (!first) first = err;
		}
	$endfor
	if (first) return first~;
}

<*
 Wait for the first of the tasks to end and cancel the others; its position among the arguments. Await it for its
 result.
*>
macro sz? race(...) {
	$assert $vacount > 0 : "race needs a task";
	Coroutine* me = running()!;
	uint[2][$vacount] tasks; // index and generation: a slot may be given back and used again while this waits
	$for var $i = 0; $i < $vacount; $i++:
		find_coroutine(me.scheduler, $vaarg[$i].index, $vaarg[$i].generation)!;
		tasks[$i] = { $vaarg[$i].index, $vaarg[$i].generation };
	$endfor
	defer foreach (t : tasks) {
		if (try co = find_coroutine(me.scheduler, t[0], t[1])) stop_awaiting(co, me);
	}
	while (true) {
		foreach (i, t : tasks) {
			if (try co = find_coroutine(me.scheduler, t[0], t[1])) {
				if (co.state != DONE) continue;
			}
			foreach (j, other : tasks) {
				if (j == i) continue;
				if (try co = find_coroutine(me.scheduler, other[0], other[1])) cancel_with(co, CANCELLED);
			}
			return i;
		}
		uint seq = begin_wait(me);
		foreach (t : tasks) await_with(find_coroutine(me.scheduler, t[0], t[1])!!, me, seq);
		suspend(me)!;
	}
}

// Make `me` the awaiter of `co` for wait `seq`.
fn void await_with(Coroutine* co, Coroutine* me, uint seq) @private {
	co.awaiter = me.index;
	co.awaiter_generation = me.generation;
	co.awaiter_seq = seq;
}

// Forget that `me` awaits `co`, once its wait is over.
fn void stop_awaiting(Coroutine* co, Coroutine* me) @private {
	if (co.awaiter == me.index && co.awaiter_generation == me.generation) co.awaiter = 0;
}

module synx <Value, Argument>;

alias TaskFn @private = fn Value?(Argument);

struct Block @private {
	Value result @if(Value::typeid != void::typeid); // first, so a Task{Value} finds it without knowing Argument
	TaskFn f;
	Argument arg;
}

fn void run_block(void* block, fault* failed) @private {
	Block* b = block;
	$if Value::typeid == void::typeid:
		if (catch err = b.f(b.arg)) *failed = err;
	$else
		Value? result = b.f(b.arg);
		if (catch err = result) {
			*failed = err;
			return;
		}
		b.result = result;
	$endif
}

fn Task{Value}? launch(Scheduler* s, TaskFn f, Argument arg, sz stack, uint parent, bool keep) @private {
	Coroutine* co = start_coroutine(s, &run_block, Block::size, stack, parent, keep)!;
	*(Block*)co.block = { .f = f, .arg = arg };
	return { co.index, co.generation, s };
}

module synx <Value>;

<*
 A handle of a coroutine that gives a `Value`, as `synx::go` returns it. Copies are safe; once the coroutine was given
 back, it gives STALE_TASK.
*>
struct Task {
	uint index;
	uint generation;
	Scheduler* scheduler;
}

<*
 Wait for the task to end; its value or its fault. Awaited by its parent, the task is given back, and the handle goes
 stale. CANCELLED, or a child's fault, when the waiting coroutine is interrupted first.
*>
fn Value? Task.await(self) {
	Coroutine* me = running()!;
	Coroutine* co = find_coroutine(self.scheduler, self.index, self.generation)!;
	while (co.state != DONE) {
		await_with(co, me, begin_wait(me));
		if (catch err = suspend(me)) {
			if (try still = find_coroutine(self.scheduler, self.index, self.generation)) stop_awaiting(still, me);
			return err~;
		}
		// given back by its parent meanwhile, the slot may hold another coroutine
		co = find_coroutine(self.scheduler, self.index, self.generation)!;
	}
	stop_awaiting(co, me);
	fault failed = co.failed;
	$if Value::typeid != void::typeid:
		Value result = *(Value*)co.block;
	$endif
	// its parent gives it back, or whoever awaits it when the scheduler owns it
	if (co.parent == me.index || (!co.parent && !co.keep)) give_back(self.scheduler, co);
	if (failed) return failed~;
	$if Value::typeid != void::typeid:
		return result;
	$endif
}

<* Cancel the task: its next wait returns CANCELLED, and so do its children's. Nothing when it has ended. *>
fn void Task.cancel(self) {
	if (try co = find_coroutine(self.scheduler, self.index, self.generation)) cancel_with(co, CANCELLED);
}

<* Whether the task has ended; a stale handle has. *>
fn bool Task.done(self) {
	if (try co = find_coroutine(self.scheduler, self.index, self.generation)) return co.state == DONE;
	return true;
}

<*
 Cancel the task and run it and its children until they have returned, now, without running the scheduler's other
 coroutines: for a host about to free what the task uses. A task that is running, such as the caller's own, is only
 cancelled.
*>
fn void Task.finish(self) {
	Scheduler* s = self.scheduler;
	Coroutine*? found = find_coroutine(s, self.index, self.generation);
	if (catch found) return;
	cancel_with(found, CANCELLED);
	Scheduler* outer = current_scheduler;
	current_scheduler = s;
	defer current_scheduler = outer;
	// shortcut: a bounded number of steps, for a coroutine that waits again after it was cancelled
	for (int step = 0; step < 10_000 && found.generation == self.generation && found.state != DONE; step++) {
		Coroutine*? next = ready_in(s, found);
		if (catch next) break;
		resume(s, { next.index, next.generation, next.wait_seq });
	}
}
