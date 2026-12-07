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

- [x] `examples/hello` opens a window on macOS, shows text, and exits with status 0 when the window is closed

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

- [x] Using a released handle is detected (unit test; `mise run test`)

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
- An entity renders again after its `update` handles a message, unless the update calls `cx.skip_render()` (ADR-0019); `cx.notify()` marks it dirty from elsewhere; only dirty entities render again

### Acceptance criteria

- [x] Only notified entities have `render` called (unit test counting calls)
- [x] An update renders its entity again unless it calls `cx.skip_render()` (unit test counting calls)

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

- An event handler is a message value, not a closure (C3 lambdas do not capture): `cx.on_click(msg)` sends it to the entity rendering the element, `cx.on_click(handle, msg)` to another entity, and `cx.on_click(&Demo.toggle)` or `cx.on_click(&Demo.move, RIGHT)` runs a method of the rendering entity in place of its update (ADR-0019)
- The entity receives the message in its `update` function

### Acceptance criteria

- [x] In `examples/counter`, clicking the `div` that acts as a button increments the count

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

- [x] While nothing is touched, the frame counter does not increase (checked through REQ-DBG-003)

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

- [x] `Cx` is the only context type in the public API (checked over the public API listing)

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

- [x] A unit test that triggers re-entry does not panic and the messages are handled in order

### Dependencies

- REQ-CORE-004

## REQ-CORE-008: Background tasks

| Item | Value |
|------|-------|
| ID | REQ-CORE-008 |
| Priority | Must |
| Stage | v0.2 |
| Status | Draft |

### Description

- Run a function with its data on a worker thread, and deliver the result to an entity as a message on the UI thread (ADR-0013)
- `handle.spawn(cx, &work, input)` runs `work(input)` on a new thread; its return value, of the entity's message type, reaches `update` at the start of a frame, like any message
- Delivering a result wakes the frame loop: the backend's `wake` makes a waiting `next_event` return
- Each task starts a thread of its own by default; after `app.start_task_pool(n)`, tasks wait for one of `n` worker threads and start in the order they were spawned
- `App.free` waits for running tasks and drops their results and the tasks still queued for the pool

### Acceptance criteria

- [x] Results computed on workers reach the entity's `update` on the UI thread in the order they finish, with and without a pool (`libs/core/test/task_test.c3`)
- [ ] In `examples/tasks` the window stays responsive while heavy work runs

### Dependencies

- REQ-CORE-004

## REQ-CORE-009: Timers

| Item | Value |
|------|-------|
| ID | REQ-CORE-009 |
| Priority | Should |
| Stage | v0.2 |
| Status | Draft |

### Description

- Deliver a message to an entity after a delay (`handle.send_after`), or at a fixed interval (`handle.send_every`); both return a `TimerId` for `cancel_timer`
- Due timers are delivered earliest first at the start of a frame. A repeating timer that missed intervals while the app was busy sends once, then keeps its rhythm. Timers of released entities end
- While nothing needs drawing, the run loop sleeps until the next timer is due; `App.set_time` fixes the time timers see, for tests

### Acceptance criteria

- [x] With controllable time, a timer message arrives at the expected time (unit test)

### Dependencies

- REQ-CORE-004

## REQ-CORE-010: Nested views

| Item | Value |
|------|-------|
| ID | REQ-CORE-010 |
| Priority | Should |
| Stage | v0.1 |
| Status | Draft |

### Description

- A view places another view's element tree inside its own with `cx.view(handle)` (ADR-0014)
- The child's root element takes the place of the mount in layout
- Parent and child render independently: a notify renders only the notified view

### Acceptance criteria

- [x] A child view's elements are laid out, drawn and clicked inside the parent (unit test)
- [x] Notifying the child renders only the child, and the parent's render reuses the child's tree (unit test counting renders)
- [x] A released child draws nothing, and a child mounted twice is drawn once (unit test)

### Dependencies

- REQ-CORE-002, REQ-CORE-003

## REQ-CORE-011: Views render again when what they read changes

| Item | Value |
|------|-------|
| ID | REQ-CORE-011 |
| Priority | Must |
| Stage | v0.2 |
| Status | Draft |

### Description

- While a view renders, the entities it reads through handles (`handle.get(cx)`) are recorded (ADR-0016)
- When a recorded entity is notified, every view that read it in its last render renders again; no subscription is written by hand
- A view's record is replaced on each of its renders, so what it no longer reads stops rendering it
- `handle.peek(ctx)` reads without recording, for fields that do not change what the view shows, such as the handler a component keeps (`handle.on_change` of a kit component); `cx.repaint()` in an update renders the entity again without its readers, for changes only it shows, such as a caret blink

### Acceptance criteria

- [x] A view that read another entity in its render renders again when that entity is notified, and a view that did not read it does not (unit test counting renders)
- [x] After a render that no longer reads the entity, notifying it does not render the view again (unit test)
- [x] A peek in render is not recorded, and a repaint renders the entity but not the view that read it (unit tests); a caret blink of a text field or editor whose parent keeps its `on_change` renders only the field (`libs/kit/test/render_cost_test.c3`)

### Dependencies

- REQ-CORE-002, REQ-CORE-003, REQ-CORE-005

## REQ-CORE-012: Global state

| Item | Value |
|------|-------|
| ID | REQ-CORE-012 |
| Priority | Should |
| Stage | v0.2 |
| Status | Draft |

### Description

- One value per type is kept by the App, set with `qbui::set_global(ctx, value)` and read anywhere with `cx.global(Type)`, so state such as settings or the signed-in user needs no handle passed down through views (ADR-0016)
- A global is an entity: it is changed with messages (`qbui::global_handle(ctx, Type)` gives its handle) or by setting it again, and views that read it render again as in REQ-CORE-011

### Acceptance criteria

- [x] A view several levels down reads a global without a handle, and renders again when the global is notified (unit test)
- [x] Reading a global that was never set fails with NO_GLOBAL (unit test)

### Dependencies

- REQ-CORE-002, REQ-CORE-011

## REQ-CORE-013: Multiple windows

| Item | Value |
|------|-------|
| ID | REQ-CORE-013 |
| Priority | Should |
| Stage | v0.4 |
| Status | Draft |

### Description

- `app.open_window(options, root)` opens another window with its own root view; one App runs all of them on one thread (ADR-0024)
- Each window has its own root view, focus, hovering and pointer state; entities, globals, fonts and images are shared
- The App ends when its last window closes
- Moved here from REQ-FUT-004 for the inspector (REQ-DBG-007)

### Acceptance criteria

- [x] An example opens a second window whose view changes when an entity shown in the first window changes (`examples/views`)
- [x] Closing one of two windows keeps the App running; closing the last ends it (unit test with the headless backend)

### Dependencies

- REQ-CORE-001, REQ-GFX-001
