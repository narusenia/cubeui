# synx

Stackful coroutines for C3, on one thread each, driven by a host's loop or by `synx::run`. It does not import qbui, so it can be split out.

```c3
fn sz? total_size(String[] urls) {
	Task{sz} a = synx::go(&size_of, urls[0])!;   // children run on their own stacks
	Task{sz} b = synx::go(&size_of, urls[1])!;
	sz total;
	synx::@timeout(2 * time::SEC) {               // late waits return TIMED_OUT
		total = a.await()! + b.await()!;
	}!;
	return total;
}

sz total = synx::run(&total_size, urls)!;
```

- **Coroutines**: `synx::go(&f, arg)` starts `fn Value? f(Argument)` with a copy of `arg` as a child of the running coroutine and gives a `Task{Value}`, a handle with a generation (`STALE_TASK` once given back). A parent that returns waits for its children; a child's fault cancels its siblings and reaches the parent. `synx::detach` belongs to the scheduler instead.
- **Cancelling** is cooperative: `task.cancel()`, and its next wait (`await`, `sleep`, `yield`, a channel or a future) returns `CANCELLED`; return it so the defers run.
- **Waiting**: `task.await()`, `synx::all`, `synx::race` (cancels the rest), `synx::sleep(d)`, `synx::@timeout(d) { ... }`, `Future{T}` completed by its `Promise{T}` from any thread, and `Channel{T}` of any capacity, which its sender closes.
- **The scheduler**: one per thread. A host makes it with `sched.init(wake, data)`, starts coroutines with `sched.go(&f, arg)` and calls `sched.poll(now)` from its loop, with its own time; `wake` is called from the thread that completes a promise. `synx::run` does the same with the system clock, for a program without a loop.
- **Limits**: coroutines share their thread's temp allocator, so temp memory is good until the next wait, and a `@pool` must not hold a wait. A promise must be completed before its scheduler is freed: a host joins the threads that hold promises first.
- **Stacks**: reserved from the system with a guard page below (256 KiB by default; only the touched pages take memory), so an overflow stops the program; finished ones go back to a pool. They are switched by a naked function for each calling convention: AAPCS64, System V x64 and Windows x64, which also moves the stack's bounds in the thread information block. `Fiber` is that low layer, resumed and suspended by hand.

```sh
c3ro test -p synx
```
