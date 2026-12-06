# ADR-0028: The library is named qbui

- Status: Accepted
- Date: 2026-12-06

## Context

The working name cubeui (cube + ui) was long for module prefixes (`cubeui_core`, `cubeui_vulkan`) and environment variables, and the project needed a name that is short and rarely taken before its first release.

## Decision

- The library, its modules, members, environment variables and repository are named qbui, read "cube ui": q for cube, then ui
- Every use of cubeui is replaced, in code and in documents, including earlier ADRs
- Rejected: u3i (short and untaken, but its reading is not clear from the spelling); cubui, diced, cubist, tofu (nicer words, but taken more often or further from "ui")

## Consequences

- Modules are `qbui`, `qbui_core`, `qbui_macos`, `qbui_linux`, `qbui_windows`, `qbui_vulkan` and `qbui_sdl3`; environment variables start with `QBUI_`
- The GitHub repository is renamed to qbui; GitHub forwards the old URL
- On npm the name is held by an empty package from 2015; crates.io and PyPI have none
