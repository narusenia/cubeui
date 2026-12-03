# ADR-0003: Frame arena and entity arena

- Status: Accepted
- Date: 2026-12-04

## Context

The element tree is rebuilt on each render (ADR-0002). Users should not have to free memory by hand.

## Decision

- The element tree, layout results and draw batches live in a per-frame arena that is dropped as a whole every frame
- Entity state lives in the App's arena and is reached through handles
- Values that must survive to the next frame (layout caches and similar) are kept internally the same way as entity state
- Rejected: keeping the element tree and updating it by diffing, as with a virtual DOM (complex, hard to debug)
- Rejected: users pass and manage allocators (worse to write, leaks likely)

## Consequences

- Leaks and double frees are mostly ruled out, and allocation is fast
- The element tree cannot be carried to the next frame; values to keep go into entities
- Rebuild cost is kept low by not drawing when nothing changed (REQ-CORE-005)
