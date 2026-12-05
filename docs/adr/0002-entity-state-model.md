# ADR-0002: Entities with handles, messages and one context type

- Status: Accepted; handlers and `cx.notify()` amended by ADR-0019
- Date: 2026-12-04

## Context

UI state must be easy to manage and to observe. gpui keeps state in entities and handles events with closures. C3 lambdas cannot capture variables, and C3 has no borrow checker. Pain points of gpui that cubeui should avoid: several context types (`App`, `Window`, `Context<T>`), a run-time panic when an entity being updated is leased again, weight around lifetimes and closures, and a library tied to its application with thin documentation.

## Decision

- State lives in entities owned by the App in an arena; code refers to them through typed generational handles, not pointers
- An entity has `update` (receives a message, changes state, calls `cx.notify()`) and `render` (builds the element tree)
- Event handlers are a handle plus a message value (`cx.send(handle, msg)`), not closures
- One context type, `Cx`
- A message sent to an entity that is being updated is queued and handled after the update, in order; it does not panic
- Rejected: Elm-style single Model / Msg / update / view (more message definitions; parts of it are kept through message values)
- Rejected: pure immediate mode as in Dear ImGui or Clay (state left to the user; weak for observing state)

## Consequences

- Stale handles are detected by the generation check
- All state in one place makes entity lists and message logs possible (REQ-DBG-004, REQ-DBG-005)
- Handlers cannot capture local variables; values they need go into the message or the entity state
