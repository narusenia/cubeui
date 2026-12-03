# ADR-0007: Own layout engine as a separable member

- Status: Accepted
- Date: 2026-12-04

## Context

cubeui needs flex layout. Existing engines (Taffy, Yoga) would add dependencies.

## Decision

- Write the layout engine in this repository, in the member `flex/`
- `flex/` does not import cubeui, so it can be split out as a library later
- Rejected: Taffy, Yoga (dependencies; against ADR-0005)

## Consequences

- Layout is tested without a GPU (REQ-STYLE-003)
- A mise task checks the boundary (REQ-OPS-003)
