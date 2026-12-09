# ADR-0046: Signals built on observed reads, with methods in place of closures

- Status: Accepted
- Date: 2026-12-10

## Context

A view renders again when an entity it read changes (ADR-0016, REQ-CORE-011). Values smaller than an entity, such as a count or a filter, need an entity of their own or live in a bigger one, so a change renders more than it has to; values computed from others are computed again on every render; and work that should follow a change, such as saving or loading, is written by hand in each handler. SolidJS answers these with signals, memos, effects and resources, and with updates to single DOM nodes instead of running components again.

## Decision

- `Signal{T}`, `Memo{T}`, effects and `Resource{T}` (REQ-CORE-014 to 017) are built on the reads the core already records: reading one in a render, a memo or an effect records the reader, and a change renders or runs what read it.
- Views keep building their element tree again when they render. A region that should render alone is `cx.region(&Type.method)` (REQ-CORE-016), a view without a type of its own drawn by a method, so a single changing value costs what a nested view costs. A macro body cannot be run again on its own, so the region is a method, as memos and effects are.
- Memos and effects are methods of their entity, given as `&Type.method`, as handlers are: C3 lambdas capture nothing, and the entity is what a closure would capture. A value a method needs beyond its entity's fields goes with it as an argument, as with handlers.
- Rejected: updating single elements in place, as SolidJS does with DOM nodes. qbui does not diff, building elements is cheap in an arena, and drawing and layout run for a change either way, so the gain is small, while patching would bring back element state and partial layout.
- Rejected: closures from a macro that copies captured values into an allocation. Its lifetime would be hidden, and methods already cover the cases.

## Consequences

- Entities, handles and `get` stay as they are; signals are a lighter way to hold state, not a replacement.
- A memo or effect cannot be written inline in a render; it is a method with a name.
