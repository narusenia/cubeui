# SYNX requirements (synx, the coroutine library)

synx is a library of coroutines for C3, in the workspace member `libs/synx/`, which never imports qbui; qbui uses it and is its first user (ADR-0047).

## REQ-SYNX-001: Coroutines

| Item | Value |
|------|-------|
| ID | REQ-SYNX-001 |
| Priority | Should |
| Stage | v0.10 |
| Status | Draft |

### Description

- `synx::go(&f, arg)` runs `f` with a copy of `arg` on a stack of its own, which suspends and resumes where it stopped, on macOS (arm64), Linux (x64) and Windows (x64); it returns a `Task{R}`, a handle with a generation
- Stacks have a guard page and a size chosen when the coroutine starts (256 KiB by default), and go back to a pool when it ends
- Children never outlive their parent: a parent that returns waits for them, one that fails or is cancelled cancels them; a child's fault cancels its siblings and reaches the parent; `synx::detach` belongs to the scheduler
- Cancelling is cooperative: the next wait returns `synx::CANCELLED` and defers run
- Moved from REQ-FUT-009

### Acceptance criteria

- [x] Unit test: two coroutines suspend and resume in turn, each keeping its locals
- [x] Unit test: a cancelled coroutine gets `CANCELLED` at its next wait, runs its defers and never resumes; its stack goes back to the pool
- [x] Unit test: a parent waits for its children, a child's fault cancels its siblings and reaches the parent, and a stale task handle gives `STALE_TASK`
- [x] Overflowing a stack stops the program at the guard page (a test in a child process)
- [ ] The tests pass in CI on macOS, Linux and Windows

### Dependencies

- None

## REQ-SYNX-002: Waiting

| Item | Value |
|------|-------|
| ID | REQ-SYNX-002 |
| Priority | Should |
| Stage | v0.10 |
| Status | Draft |

### Description

- One scheduler per thread, driven by its host with `poll(now)`, which takes its time from the host and runs ready coroutines in the order they became ready; a `wake` function tells the host when another thread completed something; `synx::run` drives one without a host
- A coroutine waits for a task (`await`, `synx::all`, `synx::race`), a time (`synx::sleep`, `synx::@timeout`), a `Future{T}` completed through its `Promise{T}` from any thread, or a value on a `Channel{T}`, which its sender closes

### Acceptance criteria

- [x] Unit test: a coroutine waiting for a future completed on another thread resumes with its value
- [x] Unit test: a coroutine sleeping for a time resumes when `poll` is given that time, and `@timeout` cancels its body when it runs late
- [x] Unit test: a channel passes values between two coroutines in order, and after `close` its receiver reads what is left, then `CLOSED`
- [x] Unit test: completing a promise whose waiter was cancelled returns false and frees the value

### Dependencies

- REQ-SYNX-001
