# ADR-0012: Code structure rules

- Status: Accepted
- Date: 2026-12-04

## Context

The code base should be easy to maintain.

## Decision

- Dependencies go one way: `examples` → `backend/*` → `cubeui` → `flex`, `text`; `mise run check:deps` fails on a reverse import
- One concern per module, matching the requirement scopes (`cubeui::entity`, `cubeui::style`, `cubeui::input`, ...); split a file by concern when it grows
- Values from outside (files, fonts, SVG, OS failures) return C3 Optionals (faults); internal preconditions use `@require` and `assert`, checked in debug builds
- The public API is the `cubeui` module; internals go under `cubeui::internal::*`, which examples do not import (checked)
- Tests run without a GPU where possible: unit tests for layout, state and text metrics; headless image comparison for appearance
- Comments say why; requirement IDs appear in code only in checks and check tasks

## Consequences

- Several mise check tasks guard the structure (REQ-OPS-003)
