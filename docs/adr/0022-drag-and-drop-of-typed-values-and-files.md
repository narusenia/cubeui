# ADR-0022: Drag and drop carries typed values and files

- Status: Accepted
- Date: 2026-12-05

## Context

REQ-INPUT-006 asks for dragging an element onto another. Applications drag their own items (cards, rows) and files from the system. With raw pointer handlers alone (ADR-0021) every application would track the drag, draw what follows the pointer and find the target itself.

## Decision

- `cx.drag(value)` among an element's arguments makes it draggable and carries a copy of `value`
- `cx.on_drop(&T.m[, arg])` takes a method whose last parameter is the dropped value; a target accepts only values of that type, compared by `typeid`
- While dragging, a copy of the element follows the pointer, and targets that accept the value show `Style.drop_over` colors
- Files from the system drop as `Paths` on targets whose method takes `Paths`; the backend reports them
- Rejected: only `on_drag_start`, `on_drag_move` and `on_drag_end` events (each application would rebuild the same drag)
- Rejected: an untyped `any` payload checked by the handler (the type check moves from the call to every handler)

## Consequences

- A drag starts after the pointer moves a few pixels with the button down, so a click on a draggable element is still a click
- The value is copied into an arena that lives until the drop ends
- Backends report file drops; SDL3 has them, and the native backends must too
