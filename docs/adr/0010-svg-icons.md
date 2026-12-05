# ADR-0010: Icons as SVG paths

- Status: Accepted
- Date: 2026-12-04

## Context

cubeui should make icons easy, with color and size set by styles.

## Decision

- An icon element reads a subset of SVG (paths and fills) and draws it with vector paths (REQ-GFX-006, REQ-GFX-011)
- No icon set is bundled for now (REQ-FUT-007); ADR-0025 adds icon sets as enums and the few icons cubeui uses itself
- Rejected: icon fonts (coupled to the text system, harder to recolor)

## Consequences

- Icons come after vector paths (v0.4)
