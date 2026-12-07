# ADR-0001: The repository is a c3ro workspace

- Status: Superseded (ADR-0035)
- Date: 2026-12-04

## Context

qbui has parts that should stay separate: the core, a layout engine and text handling that may become their own libraries, backends, and examples. c3ro supports workspaces: several packages in one repository with one lock file.

## Decision

- The repository is a c3ro workspace with these members:
  - `qbui/`: the core (App, entities, element tree, styles, input, animation, debugging)
  - `flex/`: the layout engine; does not import qbui (ADR-0007)
  - `text/`: fonts, shaping, glyph atlas; does not import qbui (ADR-0008)
  - `backend/sdl3/`: the SDL3 backend; native backends go next to it (`backend/macos/` and so on)
  - `examples/*`: one member per example
- `test/` at the root holds headless image comparisons and snapshots
- The core does not import any backend; the application picks a backend and passes it to the App
- Rejected: one package (the split-out boundaries could not be checked)

## Consequences

- Boundaries are checked by mise tasks (REQ-OPS-003)
- The names `flex` and `text` are provisional; final names are chosen when they are split out (TBD)
