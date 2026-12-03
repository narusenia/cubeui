# ADR-0013: Background tasks and messages instead of async

- Status: Accepted
- Date: 2026-12-04

## Context

C3 has no async or await, and nothing in the plan provided it. A UI needs to run I/O and heavy work off the UI thread, bring results back to the UI, and fire timers. A general async runtime in C3 would need stack switching written per OS and CPU, a project about the size of cubeui itself.

## Decision

- cubeui does not provide general async
- Work runs on worker threads; its result comes back to an entity as a message, the same way events do (ADR-0002) (REQ-CORE-008)
- Timers deliver messages after a delay or at an interval (REQ-CORE-009)
- A general async library, independent of cubeui, is left for later (REQ-FUT-009)
- Rejected: a general async library now (size; no language support in C3)

## Consequences

- No await: work that has several steps is written as several messages
