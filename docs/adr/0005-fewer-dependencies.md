# ADR-0005: Fewer dependencies over time

- Status: Accepted
- Date: 2026-12-04

## Context

cubeui aims to be light. Writing everything at once would delay the first usable version.

## Decision

- Start with a dependency that works, behind cubeui's own interface, and replace it with native or own code stage by stage
- Applied to drawing (ADR-0006), text (ADR-0008) and images (ADR-0011)
- Rejected: no dependencies from the start (the API, layout and text could not be tried until every platform layer exists)

## Consequences

- Interfaces must be shaped for the final implementation, not after the first dependency
- Some dependencies stay for a while; the limitations document lists them
