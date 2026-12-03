# CORE requirements (App, entities, element tree and frame loop)

## REQ-CORE-001: App and window lifecycle

| Item | Value |
|------|-------|
| ID | REQ-CORE-001 |
| Priority | Must |
| Stage | v0.1 |
| Status | Draft |

### Description

- `App` opens a window through the backend it is given and runs the frame loop until the window is closed

### Acceptance criteria

- [ ] `examples/hello` opens a window on macOS, shows text, and exits with status 0 when the window is closed

### Dependencies

- REQ-GFX-001

## REQ-CORE-002: Entity handles

| Item | Value |
|------|-------|
| ID | REQ-CORE-002 |
| Priority | Must |
| Stage | v0.1 |
| Status | Draft |

### Description

- Application state lives in entities owned by the App in an arena (ADR-0002)
- Code refers to an entity through a typed handle: a generational ID, not a pointer
- Create, read, update and release entities through the handle

### Acceptance criteria

- [ ] Using a released handle is detected (unit test; `mise run test`)

### Dependencies

- None

## REQ-CORE-003: View render and element tree

| Item | Value |
|------|-------|
| ID | REQ-CORE-003 |
| Priority | Must |
| Stage | v0.1 |
| Status | Draft |

### Description

- An entity that renders builds its element tree from scratch on each render (ADR-0003)
- `cx.notify()` marks the entity dirty; only dirty entities render again

### Acceptance criteria

- [ ] Only notified entities have `render` called (unit test counting calls)

### Dependencies

- REQ-CORE-002

## REQ-CORE-004: Events as messages to entities

| Item | Value |
|------|-------|
| ID | REQ-CORE-004 |
| Priority | Must |
| Stage | v0.1 |
| Status | Draft |

### Description

- An event handler is a handle plus a message value (`cx.send(handle, msg)`), not a closure (C3 lambdas do not capture)
- The entity receives the message in its `update` function

### Acceptance criteria

- [ ] In `examples/counter`, clicking the `div` that acts as a button increments the count

### Dependencies

- REQ-CORE-002
- REQ-INPUT-001

## REQ-CORE-005: No drawing when nothing changed

| Item | Value |
|------|-------|
| ID | REQ-CORE-005 |
| Priority | Should |
| Stage | v0.1 |
| Status | Draft |

### Description

- Frames are drawn only when an entity was notified, an input changes hover or press state, or an animation runs

### Acceptance criteria

- [ ] While nothing is touched, the frame counter does not increase (checked through REQ-DBG-003)

### Dependencies

- REQ-CORE-003

## REQ-CORE-006: One context type

| Item | Value |
|------|-------|
| ID | REQ-CORE-006 |
| Priority | Must |
| Stage | v0.1 |
| Status | Draft |

### Description

- Public functions that need context take one type, `Cx`, instead of separate app, window and entity contexts (a pain point of gpui)

### Acceptance criteria

- [ ] `Cx` is the only context type in the public API (checked over the public API listing)

### Dependencies

- REQ-CORE-002

## REQ-CORE-007: Re-entrant updates are queued

| Item | Value |
|------|-------|
| ID | REQ-CORE-007 |
| Priority | Must |
| Stage | v0.1 |
| Status | Draft |

### Description

- Sending a message to an entity that is being updated does not panic (a pain point of gpui); the message is queued and handled after the current update, in order

### Acceptance criteria

- [ ] A unit test that triggers re-entry does not panic and the messages are handled in order

### Dependencies

- REQ-CORE-004
