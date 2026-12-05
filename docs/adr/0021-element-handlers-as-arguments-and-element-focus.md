# ADR-0021: Element handlers are arguments, and the focus belongs to an element

- Status: Accepted
- Date: 2026-12-05

## Context

Handlers were statements in an element's body (`cx.@div(ROW) { cx.on_click(...); cx.text(...); };`), side by side with the element's children, so the body mixed what the element does with what it holds, and `text` and `box`, which have no body, could not take handlers. Only clicks and hovering had handlers; keys, text and raw pointer events went to `key`, `text` and `pointer` methods of the entity, and the focus belonged to an entity, so two fields of one entity could not be told apart. REQ-INPUT-007 asks for a handler for every kind of input. A handler made at render time carries a message copied then, so a message cannot carry an event that happens later.

## Decision

- Handlers are arguments of the element macros after the style: `cx.@div(ROW, cx.on_click(&List.select, i), cx.on_hover(&List.preview, i)) { ... };`, `cx.text("Open", LINK, cx.on_click(&Doc.open))`. The macros tell styles and handlers apart by type. Handlers in the body are removed
- Handlers without an event (`on_click`, `on_right_click`, `on_double_click`, `on_enter`, `on_leave`, `on_focus`, `on_blur`, `on_key(chord, ...)`) keep the three forms of ADR-0019
- Handlers with an event (`on_hover`, `on_key_down`, `on_key_up`, `on_text`, `on_pointer_down`, `on_pointer_move`, `on_pointer_up`, `on_scroll`, `on_drop`) take only a method of the rendering entity, which gets the event as its last parameter, after the optional argument: `fn void List.drag(&self, Cx* cx, int i, PointerEvent e)`
- The focus belongs to an element, remembered by its key (`Element.key`). Keys and text go to the focused element, then to its ancestors across views; a handler takes the event unless it calls `cx.propagate()`
- The entity methods `key`, `pointer` and `text` are removed; `TextField` uses element handlers
- Rejected: messages built from the event by a function passed with the handler (every handler would need a function next to the message)
- Rejected: reading the event from `cx` in a handler of the `on_click` shape (its type is only checked at run time)
- Rejected: keep the entity focus and run the key handlers of all its elements (fields of one entity cannot be told apart)
- Rejected: every handler passes the event on unless it stops it, as in the DOM (most handlers would need a call to stop)

## Consequences

- Breaking: every `cx.on_*` call moves into the element's arguments, and entities with `key`, `pointer` or `text` methods move them to element handlers
- Tab moves between focusable elements, also within one entity
- Elements keep handlers in their arena as today; an element with many handlers takes one `Handlers` block
