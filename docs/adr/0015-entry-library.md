# ADR-0015: One library for applications to add

- Status: Accepted
- Date: 2026-12-04

## Context

The core (`cubeui`) opens no window, because backends depend on it and not the other way round (ADR-0012). An application therefore had to add the backend, `cubeui_sdl3`, by name, and its code named the backend (`cubeui_sdl3::Window`, `cubeui_sdl3::open`). With native backends coming (v0.5 to v0.7), every application would have to change its dependency and code per OS. c3ro picks the member of a git workspace whose name matches the dependency's name, which defaults to the repository's name.

## Decision

- The workspace member `cubeui/` is the library applications add. It depends on the core and the platform's default backend, and adds `cubeui::Window` and `cubeui::open_window` to the `cubeui` module (since v0.4: `App.open_window`, ADR-0024)
- The core moves to `core/` as the library `cubeui_core`; its module stays `cubeui`, so application code imports `cubeui` as before
- Dependencies go examples → `cubeui` → `backend/*` → `cubeui_core` → `flex`, `text`; examples never name a backend, checked by `mise run test`
- Applications that choose the backend themselves, and tests and tools that need a backend's own API (headless rendering, the benchmark), add `cubeui_core` and the backend directly instead of `cubeui`; `App.run` takes any `Backend` (since v0.4: the App runs on any `Platform` and its `Surface`s, ADR-0024)
- Rejected: the core depending on a backend (breaks the direction of ADR-0012 and makes headless tests of the core need a window system)
- Rejected: keep adding `cubeui_sdl3` by name (application code and dependencies change when the backend does)
- Deferred to v0.5, when there is a second backend to choose: choosing it inside `cubeui` with a C3 feature (both backends are still fetched and linked), or dependencies that c3ro adds only when a feature is chosen

## Consequences

- `c3ro add github:NaruseNia/cubeui` without `--name` gives a working application setup
- Choosing the backend per OS is done once, in `cubeui/`
- `cubeui` always brings its default backend; an application that adds it cannot drop SDL3
- The library name (`cubeui_core`) and the module name (`cubeui`) of the core differ
