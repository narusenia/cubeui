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

- A coroutine runs a function on a stack of its own and can suspend and be resumed from where it stopped, on macOS (arm64), Linux (x64) and Windows (x64)
- Its stack size is chosen when it starts; it ends when its function returns or when it is cancelled, and its stack is freed
- Moved from REQ-FUT-009

### Acceptance criteria

- [ ] Unit test: two coroutines suspend and resume in turn, each keeping its locals
- [ ] Unit test: a cancelled coroutine never resumes and its stack is freed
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

- A scheduler resumes coroutines that are ready; a host, such as an app's frame loop, runs it and is woken when something one waits for is done
- A coroutine waits for a future that another thread or the host completes, for a time, or for a value on a channel

### Acceptance criteria

- [ ] Unit test: a coroutine waiting for a future completed on another thread resumes with its value
- [ ] Unit test: a coroutine sleeping for a time resumes after it, and a channel passes values between two coroutines in order

### Dependencies

- REQ-SYNX-001
