# ADR-0047: synx, a coroutine library independent of qbui

- Status: Accepted
- Date: 2026-12-10

## Context

qbui runs work on worker threads and sends the result back as a message (ADR-0013). A flow of several steps, such as loading, then waiting, then loading again, becomes a chain of messages and fields that hold where it is. A general async library was left for later (REQ-FUT-009) because C3 has no coroutines in the language. Child processes and file watching were taken from it in v0.8 (ADR-0031).

## Decision

### Place

- synx is a library of stackful coroutines (REQ-SYNX-001, 002). It lives in the workspace member `libs/synx/` and never imports qbui, like `libs/flex/` and `libs/rope/`, so it can move to a repository of its own once it settles.
- qbui is its first user: the core runs coroutines on the main thread from its frame loop (REQ-CORE-018), and resources can load on them (REQ-CORE-017). The dependency goes `qbui_core` → `synx`.

### Running

- One scheduler per thread, and a coroutine never leaves the thread that started it, so coroutines never run at the same time and need no locks. Work for more cores stays on worker threads; several schedulers, one per thread, can be added later without changing this.
- A host drives the scheduler: `sched.poll(now)` runs every coroutine that is ready, those made ready during the call waiting for the next one, and returns when the next timer is due. A `wake` function given to `sched.init` is called from any thread when something completes, so the host's loop wakes; qbui gives it the backend's wake. `synx::run(&main, arg)` is the same poll in a loop of its own, for programs without a host.
- synx reads no clock: time is what the host passes to `poll`, and `synx::run` alone reads the system clock. Ready coroutines run in the order they became ready. Tests are deterministic and advance time by hand, as qbui's `app.set_time` does.
- The current scheduler and coroutine are thread-locals, so code in a coroutine calls `synx::go`, `synx::sleep` and the rest without passing a context; called outside a coroutine they return `synx::NOT_IN_COROUTINE`.

### Stacks

- Each coroutine has a fixed stack reserved from the system (mmap, VirtualAlloc) with a guard page at its end, so an overflow stops the program instead of corrupting memory. The default is 256 KiB, which costs only the pages touched; `synx::go(..., stack: size)` changes it. Finished stacks go back to a pool.
- Stacks are switched by a few lines of assembly per system: macOS on arm64, Linux on x64 and Windows on x64, the last also moving the stack bounds in the thread information block. C3's `asm` is tried first, then an assembly file built with c3c. The spike (2026-12-10) found C3 enough: a `@naked` function whose body is one text `asm` statement, in Intel syntax on x64, so no assembly file is built.
- Rejected: the systems' ucontext and fibers (ucontext is deprecated on macOS and makes a system call per switch; fibers allocate their own stacks, so no pool and no guard of our own); malloc'd stacks without a guard; growing stacks (split stacks need the compiler, and copied stacks break pointers to locals, which C3 code takes freely); stackless coroutines written as state machines by macros (every local would live in a struct, and a called function could not wait).

### API

- `Task{R} t = synx::go(&f, arg)` starts `f` with a copy of `arg`, kept on the coroutine's own stack, and checks the types when it compiles; several values go in a struct. `go` is short and is not qbui's `spawn`, which runs on a worker thread.
- A `Task{R}` is a handle of a slot and a generation, as an entity handle is: copies are safe, and one used after its slot was reused gives `synx::STALE_TASK`. The result is kept on the coroutine's stack until the parent awaits it or ends.
- Errors are faults: `t.await()` gives the fault `f` returned.
- Structured: a coroutine's children never outlive it. A parent that returns waits for its children; a parent that fails or is cancelled cancels them and waits. A child's fault cancels its siblings and reaches the parent, awaited or not. `synx::detach(&f, arg)` belongs to the scheduler instead and is cancelled when the scheduler stops. qbui's `cx.go` makes the entity the parent, so releasing the entity cancels it.
- Cancelling is cooperative: `t.cancel()` marks the coroutine, its next `await`, `sleep` or `yield` returns `synx::CANCELLED`, and its defers run as it returns. A loop without a wait cannot be cancelled until it calls `synx::yield()`.
- Waiting: `Task{R}.await`; `synx::all` and `synx::race`, which cancels the rest; `synx::sleep(ms)`; `synx::@timeout(ms) { ... }`, which cancels its body; `Future{T}` and `Promise{T}`; `Channel{T}`. A `select` over channels and locks are left out: coroutines on one thread need no locks.
- `Future{T} f = synx::future(&promise)` is awaited in a coroutine; `promise.complete(value)`, from any thread, puts the value in the scheduler's inbox, guarded by one mutex, and wakes the host. A promise is a handle too: completing one whose waiter is gone does nothing and returns false, and the value is freed by the `free` function given to `synx::future`, if any.
- A `Channel{T}` is a value its coroutine owns (`ch.init(capacity: 8)`, `defer ch.free()`), of any capacity, 0 meeting sender and receiver. The sender closes it: `send` then gives `synx::CLOSED`, and `recv` gives the values left, then `CLOSED`. Freeing it gives `CLOSED` to every coroutine waiting on it.
- Allocators come last with a default, as in qbui: `sched.init(wake, allocator: mem)` for the slots, inbox and timers, `ch.init(capacity, allocator: mem)` for a channel's buffer. Stacks come from the system, and arguments and results live on them. Values are copied shallowly; what they point to belongs to the receiver.

## Consequences

- A coroutine is for flows on one thread, not for using more cores.
- Code that waits does not show it in its type: any function may wait when it runs in a coroutine, as in Go and Lua.
- The low layer, one coroutine stopped and resumed by hand, may also carry the effect handlers of e3ct, a library planned beside it; whether they share it is decided when e3ct's scope is.
