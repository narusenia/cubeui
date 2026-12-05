# ADR-0019: Handlers go to the rendering entity, and an update renders again by default

- Status: Accepted (handler placement and the `key`, `pointer` and `text` methods changed by ADR-0021)
- Date: 2026-12-05

## Context

ADR-0002 made a handler a handle plus a message, and left it to `update` to call `cx.notify()`. In practice almost every handler sends to the entity whose `render` places it, so every `render` began with `entity::Handle{Self} me = entity::current(cx);` and passed `me` to each `cx.on_click`. Almost every `update` changes what the entity shows, so almost every `update` ended with `cx.notify()`, and forgetting it left a view that did not change, with no error.

## Decision

- `cx.on_click(msg)` (and `on_right_click`, `on_double_click`, `on_enter`, `on_leave`) sends `msg` to the entity rendering the element; `cx.on_click(handle, msg)` still sends to another entity. The entity's message type is found from its `update` by reflection, and a contract checks that `msg` has that type
- A method of the rendering entity is a handler too: `cx.on_click(&Demo.toggle)` runs `Demo.toggle(&self, cx)`, and `cx.on_click(&Demo.move, RIGHT)` passes one argument. An entity needs no message enum or `update` for its own buttons; `update` stays for messages from other entities, tasks and timers
- After an entity's `update` handles a message, the entity renders again on the next frame. An `update` that changed nothing shown calls `cx.skip_render()`. `cx.notify()` stays for changes made outside `update`
- Rejected: closures as handlers (C3 lambdas do not capture)
- Rejected: keep `cx.notify()` in every `update` (the common case needs a line, and forgetting it fails silently)
- Rejected: render again only when the entity's bytes changed (a copy and a compare per message, and state behind pointers is missed)

## Consequences

- A method handler runs after the render, with the frame's other messages, like a message; it renders the entity again in the same way
- An `update` that only forwards messages renders its entity again unless it calls `cx.skip_render()`; the cost is one render of that view
- Tests that drive input must lay the tree out again after each frame, as a window does, since entities that got messages render a new tree
