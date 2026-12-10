# qbui — agent guide

qbui is a GPU-accelerated UI library for C3 (c3c 0.8.x), in the spirit of gpui, built as a c3ro workspace.

## Where things are

- Requirements: `docs/requirements/` (`REQ-{SCOPE}-{SEQ}`; start at `overview.md`)
- Plan: `docs/implementation/roadmap.md`; accepted gaps: `docs/implementation/limitations.md`
- Decisions: `docs/adr/`
- Session handoffs: `docs/handoff/` as `handoff_YYYY-MM-DD.md` (never at the repository root)
- Agent skills and rules: `.agents/skills/`, `.agents/rules/` (`.claude/` only holds symlinks into `.agents/`). The `c3` skill and rule are copied from c3ro; keep them in sync by hand until the skill moves to its own repository
- Source layout (ADR-0035): library members under `libs/`: `libs/qbui/` (the library applications add: core, kit and the default backend, ADR-0015), `libs/core/` (core, library `qbui_core`), `libs/kit/` (components such as the text field, library `qbui_kit`, ADR-0029), `libs/flex/` (layout engine), `libs/text/` (fonts and shaping), `libs/rope/` (the editor's text buffer), `libs/synx/` (coroutines, module `synx`, no dependencies), `libs/e3ct/` (absent values, ownership and temporary lifetimes, module `e3ct`, no dependencies), `libs/markdown/` (Markdown parsed into blocks and spans, module `markdown`, no dependencies), `libs/lucide/` (the Lucide icons, library `qbui_lucide`, module `qbui::lucide`, no dependencies), `libs/backend/macos/` (Cocoa and Metal, the default on macOS), `libs/backend/vulkan/` (the Vulkan renderer shared by the Linux and Windows backends), `libs/backend/linux/` (X11 with XIM on the Vulkan renderer), `libs/backend/windows/` (Win32 with IMM on the Vulkan renderer); `examples/*` and `test/` (`test/bench`, `test/release`, and `test/fonts`, downloaded by `mise run fonts`) at the root; `tools/shaders/` (Slang sources) and `tools/recipes/` (c3ro Lua recipes, such as HarfBuzz)

## Rules

- **Tools and tasks**: managed with mise (`mise.toml`). Run `mise install` once, then `mise run <task>`; add new tools and repeatable commands there, not in ad hoc scripts. `c3c` is pinned there.
- **C3 code**: read the `c3` skill before writing C3, and follow `.agents/rules/style.md` (formatting with `mise run fmt`, blank lines, comments, names). Do not guess syntax or APIs from C or other languages; check the skill references or `lib/std` of the installed c3c. Verify with `c3c` after writing.
- **Feed the c3 skill**: when C3 code fails in a way the `c3` skill does not cover (a syntax or API guess, a confusing error, a stdlib gap), add it to the skill once the fix works: a line in `SKILL.md`'s habits, the detail in the matching `references/*.md`, and an example under `examples/` (`examples/errors/` with the exact `// error:` text when `c3c compile -C` reports it). Run `bash .agents/skills/c3/examples/check.sh` and commit it with a `docs:` prefix.
- **Boundaries** (ADR-0007, ADR-0008, ADR-0012, ADR-0015, ADR-0029, ADR-0035, ADR-0044): `libs/flex/`, `libs/text/`, `libs/rope/`, `libs/synx/`, `libs/e3ct/`, `libs/markdown/` and `libs/lucide/` never import qbui; dependencies go `examples` → `qbui` → `qbui_kit`, `backend/*` → `qbui_core` → `flex`, `text`, `qbui_lucide`, `synx`, and `qbui_kit` → `markdown`; `libs/kit/` uses only the core's public API, like an application; examples never name a backend; examples do not import `qbui::internal::*`; no backend type in the public API.
- **Git**: lightweight trunk-based development until the project is stable. Cut short-lived branches with a Conventional prefix and a concrete kebab-case name (`feat/flex-row-layout`), and merge them into `main` fast-forward only. CI runs on every push to branches and to `main` and must pass.
- **Reference images**: headless render tests compare with `libs/backend/<backend>/test/reference/*.ppm`; `libs/backend/vulkan/` keeps its own, written on Linux, because text there is rasterized by FreeType instead of CoreText. On Windows it keeps `*.windows.ppm` beside them, because text there is rasterized by DirectWrite. The image and layout tests of the examples keep `*.linux.*` files beside the macOS ones, for the same reason. The Vulkan tests run only on Linux and Windows (a Linux container with lavapipe on a Mac). After an intended visual change, run `QBUI_UPDATE_REFERENCE=1 mise run test`, look at the rewritten images, and commit them.
- **Commits**: Conventional Commits prefix, one logical unit per commit, one English line.
- **No ADR IDs outside `docs/`**: do not write ADR numbers in code comments, README, task descriptions or CI files; link decisions only from `docs/` and this guide.
- **Edit `.agents/`**, not `.claude/`: `.claude/` only holds symlinks.
- **Language**: everything in English (docs, code, comments, commit messages).
- **Docs consistency**: when finishing a piece of work, check whether it affects the requirements, ADRs or roadmap under `docs/`, and if it does, update them without asking and mention the change in the report.
