# ADR-0003: Frame arena and entity arena

- Status: Accepted
- Date: 2026-12-04

## Context

The element tree is rebuilt on each render (ADR-0002). Users should not have to free memory by hand.

## Decision

- Layout results and draw batches live in a per-frame arena that is dropped as a whole every frame
- The element tree of each view lives in that view's own arena, which is reset only when the view renders again, so views that were not notified keep their tree without rendering (REQ-CORE-003)
- Each entity lives on the heap, in one store for all types, and is reached through a typed handle; its address never moves
- Values that must survive to the next frame (layout caches and similar) are kept internally the same way as entity state
- Rejected: keeping the element tree and updating it by diffing, as with a virtual DOM (complex, hard to debug)
- Rejected: users pass and manage allocators (worse to write, leaks likely)

## Consequences

- Leaks and double frees are mostly ruled out, and allocation is fast
- An element tree lives until its view renders again; values to keep across renders go into entities
- Rebuild cost is kept low by not drawing when nothing changed (REQ-CORE-005)
