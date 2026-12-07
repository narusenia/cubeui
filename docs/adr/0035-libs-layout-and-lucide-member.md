# ADR-0035: Library members under libs/, Lucide as its own member

- Status: Accepted
- Date: 2026-12-08

## Context

ADR-0001 put every member at the repository root. Since then the root has gathered eleven library members (the core, the kit, flex, text, rope, the umbrella `qbui` and four backends) next to the examples, the tests, the Slang shaders, the c3ro recipes and the downloaded test font, so the root no longer shows what is a library and what is tooling.

The Lucide icons lived in `core/src/lucide.c3`, in the module `qbui`. They are third-party data under their own licences (ISC, and MIT for the icons derived from Feather), and they need nothing from qbui: an application or another library could take the SVGs without taking the core.

## Decision

- Library members live under `libs/`: `libs/core`, `libs/kit`, `libs/flex`, `libs/text`, `libs/rope`, `libs/lucide`, `libs/qbui` and `libs/backend/{macos,vulkan,linux,windows}`; their library names do not change
- `examples/*` and `test/` (`test/bench`, `test/release`) stay at the root
- The Lucide icons are their own member, `libs/lucide` (library `qbui_lucide`), with no dependencies; its licence header stays in `src/lucide.c3` with the icons
- Its module is `qbui::lucide`: c3c 0.8.6 imports submodules with their parent (checked by compiling: `import qbui;` reaches `Lucide.X` in `qbui::lucide`, and the module `qbui` uses `Lucide` without an import), so applications keep writing `Lucide.FOLDER`
- The core (its inspector draws Lucide icons), the kit and the umbrella `qbui` depend on `qbui_lucide`
- `tools/shaders/` holds the Slang sources, and `tools/recipes/` the c3ro recipes; `libs/text` names its HarfBuzz recipe with `"build"`, because c3ro only looks in the root's `recipes/` by itself
- `mise run fonts` downloads Noto Sans JP and its licence (SIL OFL) into `test/fonts/`, not committed: only the tests, the benchmark and the `text_demo` example load it
- `libs/backend/linux` is marked for Linux only, like the Windows and macOS backends. c3ro 0.7.2 walked `examples/` first and marked a package it first reached through a dependency of another platform as not for the target, which dropped `qbui_vulkan` from the Linux backend on a macOS build; the umbrella `qbui` asked for `qbui_vulkan` on Linux and Windows as a workaround until c3ro 0.7.3 fixed it (2026-12-08), when that request was removed.
- Rejected: `module qbui_lucide;` (every user would have to import it; the submodule keeps `import qbui;` enough); keeping Lucide in the core (the icons and their licence could not be taken alone); `assets/fonts/` at the root (only tests and one example read it)

## Consequences

- Applications that take qbui members by path change `../qbui/<member>` to `../qbui/libs/<member>` (backends `../qbui/libs/backend/<os>`) and add `qbui_lucide` where they list libraries one by one; applications that use the c3ro git dependency or the release bundle change nothing
- Code that names `qbui::Lucide` with its module path writes `qbui::lucide::Lucide`; `Lucide` alone works as before
- Reference images move with their members (`libs/backend/<backend>/test/reference/`)
- Supersedes ADR-0001
