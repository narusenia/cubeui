# Roadmap

| Stage | Content | Done when |
|---|---|---|
| v0.1 | Smallest UI on macOS with SDL3: REQ-CORE-001 to 007, REQ-CORE-010, REQ-STYLE-001 to 005, REQ-TEXT-001 to 003, REQ-INPUT-001 to 003 (key events only), REQ-GFX-001 to 005, REQ-GFX-010, REQ-GFX-014 to 016, REQ-DBG-001 to 003, REQ-DBG-008, REQ-OPS-001 to 007 | The acceptance criteria of these requirements are met, and `mise run test` passes in macOS CI |
| v0.2 | Text input, background tasks, timers, observed reads and global state: REQ-CORE-008, REQ-CORE-009, REQ-CORE-011, REQ-CORE-012, REQ-OPS-009, REQ-TEXT-004 to 006, REQ-INPUT-003 (focus), REQ-INPUT-004, REQ-INPUT-005 | Japanese IME input works in `examples/input` |
| v0.3 | Animation and theme switching: REQ-ANIM-001 to 008, REQ-STYLE-006 | The acceptance criteria of these requirements are met |
| v0.4 | Element handlers, drag and drop, multiple windows, the inspector, vector drawing and performance targets: REQ-INPUT-006, REQ-INPUT-007, REQ-CORE-013, REQ-DBG-004 to 007, REQ-GFX-006, REQ-GFX-011, REQ-GFX-012, REQ-OPS-008 | The acceptance criteria of these requirements are met, and `mise run bench` checks the targets |
| v0.5 | macOS native: REQ-GFX-007, REQ-GFX-013, REQ-TEXT-007 | Every example runs on macOS without SDL3 |
| v0.6 | Linux and Windows native, on one Vulkan renderer: REQ-GFX-008, REQ-GFX-009, REQ-TEXT-008, REQ-TEXT-009 | Every test passes in Linux and Windows CI, and the examples run on both without SDL3 |
| v0.7 | Free (Windows moved into v0.6, ADR-0027); whether the editor stage moves up is decided at the v0.6 release | - |
| v0.8 | Building blocks for a text editor, shader effects, richer styles and the basic components: REQ-EDIT-001 to 016 | `examples/editor` edits files with syntax colors, several carets, completion popups, menus and file dialogs, and a gallery shows the components |
| Later | REQ-FUT-001 to 009 | Decided when work starts |

## Notes

- v0.4 order, one short branch each: element handlers as arguments, element focus and every `on_*` handler, removing the entities' `key`, `pointer` and `text` methods (the breaking changes first); drag and drop with file drops; multiple windows; entity list, message log and inspector; paths, icons with `IconName`, and canvas; performance targets. The native macOS backend moved to v0.5 so that v0.4 stays on SDL3.
- v0.4 refactors, each before the step that needs it:
  - Before multiple windows: split the `Backend` interface into one for the App (events, wake, clipboard, appearance, opening windows) and one per window (size, scale, drawing, cursor, window areas, redraw, text input)
  - With that split: the backend maps `Cursor` and `WindowArea` to its own values with a table indexed by the enum; the core enums stop following SDL's order
  - With that split: one stub backend shared by the core tests, in place of the two copies that each implement every method
  - Icon sets use enums with associated values (ADR-0025)
  - Not changed: `EaseCurve` stays a `switch` (BEZIER needs its control points); the text implementation gets an interface in v0.5, with CoreText (ADR-0008)
- Goal beyond v0.6: qbui can carry a good code editor. The editor stage (v0.8) comes after the native backends so its menus, dialogs and text measure on the native layers.
- Gaps accepted for each stage are listed in [limitations.md](limitations.md).
- v0.1: the acceptance criteria are met and `mise run test` passed in macOS CI on 2026-12-05 (commit 5b96a6d); released as v0.1.0.
- v0.4: `mise run test` and `mise run bench` passed in macOS CI on 2026-12-06 (commit d754e3d); released as v0.4.0. The dnd example (REQ-INPUT-006) and the inspector (REQ-DBG-004 to 007) were checked by hand.
- v0.5: `mise run test` and `mise run bench` passed in macOS CI on 2026-12-06 (commit b74e48d); released as v0.5.0. The macOS backend, CoreText and the shader example were checked by hand; SDL3 stays as a second backend.
- Linux and Windows are not run on SDL3 before their native backends (ADR-0006).
- `backend/sdl3/` stayed in the workspace, with its tests, after the macOS backend became the default (decided 2026-12-06), and was removed in v0.6 once the Windows backend worked (decided 2026-12-06, done 2026-12-07).
- Window layer of the native backends: each OS has its own (Cocoa, X11, Win32); `std::gfx` (c3c 0.8.6) cannot show the text an input method composes on any of them (ADR-0026, ADR-0027).
- v0.6 progress: the Vulkan renderer (`backend/vulkan/`) passes the headless image tests on Linux with lavapipe; the Vulkan loader is opened at run time, so apps start without one. c3c 0.8.6 on Linux aarch64 compiles for x86-64 unless given `--target linux-aarch64`, so local Linux checks run in an amd64 container, like the x86-64 CI runners. The X11 window layer (`backend/linux/`, XIM and the clipboard, libX11 opened at run time) presents through a Vulkan swapchain, takes file drops over XDND, follows the desktop portal's dark mode and changes of `Xft.dpi`, draws glyphs with FreeType hinted as fontconfig asks, and passes window, clipboard and drop tests under Xvfb; `qbui` picks it on Linux through per-platform dependencies (c3ro 0.7.0); the macOS backend, the SDL3 backend and the benchmark are left out of Linux builds. CI runs the tests and the examples on Ubuntu 24.04 under Xvfb with lavapipe; the examples keep Linux reference images and layout snapshots beside the macOS ones, and the shader output is checked on macOS only, because slangc on Linux orders SPIR-V differently. Windows CI (windows-latest, lavapipe from the Vulkan runtime action) runs every member's tests and every example, with the Win32 window layer (`backend/windows/`, input methods through IMM) as the default backend, and installed fonts found and glyphs rasterized through DirectWrite (HarfBuzz still shapes); the Vulkan renderer keeps `*.windows.ppm` reference images there, since Windows glyphs come from DirectWrite; HarfBuzz is built without stack cookies (`/GS-`), whose MSVC handler clashes with the runtime c3c links.
- v0.6 order, one short branch each: the Vulkan renderer with headless tests in a Linux container (lavapipe); the X11 window layer with XIM; Linux text with FreeType and fontconfig; Linux CI; Windows CI, moved ahead of the Win32 window layer because no Windows machine is at hand for building (decided 2026-12-06); the Win32 window layer with IMM on the same renderer; DirectWrite.
