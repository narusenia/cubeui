# ADR-0047: synx, a coroutine library independent of qbui

- Status: Accepted
- Date: 2026-12-10

## Context

qbui runs work on worker threads and sends the result back as a message (ADR-0013). A flow of several steps, such as loading, then waiting, then loading again, becomes a chain of messages and fields that hold where it is. A general async library was left for later (REQ-FUT-009) because C3 has no coroutines in the language. Child processes and file watching were taken from it in v0.8 (ADR-0031).

## Decision

- synx is a library of stackful coroutines, a scheduler that resumes them, futures, timers and channels (REQ-SYNX-001, 002). It lives in the workspace member `libs/synx/` and never imports qbui, like `libs/flex/` and `libs/rope/`, so it can move to a repository of its own once it settles.
- qbui is its first user: the core runs coroutines on the main thread from its frame loop and wakes the loop when one is ready (REQ-CORE-018), and resources can load on them (REQ-CORE-017). The dependency goes `qbui_core` → `synx`.
- Switching stacks is done for macOS on arm64, Linux on x64 and Windows on x64, the systems qbui runs on. Whether by a few lines of assembly per system or by the systems' fibers is decided by a first spike and recorded in its own ADR.
- Rejected: stackless coroutines written as state machines by macros (every local would have to live in a struct, and waiting inside a called function would not work).

## Consequences

- Each coroutine has a stack of its own, allocated when it starts; a stack too small overflows without a guard page unless the spike adds one.
- Workers and messages stay: a coroutine is for flows on the main thread, not for using more cores.
