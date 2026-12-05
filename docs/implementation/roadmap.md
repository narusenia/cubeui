# Roadmap

| Stage | Content | Done when |
|---|---|---|
| v0.1 | Smallest UI on macOS with SDL3: REQ-CORE-001 to 007, REQ-CORE-010, REQ-STYLE-001 to 005, REQ-TEXT-001 to 003, REQ-INPUT-001 to 003 (key events only), REQ-GFX-001 to 005, REQ-GFX-010, REQ-GFX-014 to 016, REQ-DBG-001 to 003, REQ-DBG-008, REQ-OPS-001 to 007 | The acceptance criteria of these requirements are met, and `mise run test` passes in macOS CI |
| v0.2 | Text input, background tasks, timers, observed reads and global state: REQ-CORE-008, REQ-CORE-009, REQ-CORE-011, REQ-CORE-012, REQ-OPS-009, REQ-TEXT-004 to 006, REQ-INPUT-003 (focus), REQ-INPUT-004, REQ-INPUT-005 | Japanese IME input works in `examples/input` |
| v0.3 | Animation and theme switching: REQ-ANIM-001 to 008, REQ-STYLE-006 | The acceptance criteria of these requirements are met |
| v0.4 | macOS native and richer drawing and debugging: REQ-GFX-006, REQ-GFX-007, REQ-GFX-011 to 013, REQ-TEXT-007, REQ-DBG-004 to 007, REQ-INPUT-006, REQ-INPUT-007, REQ-OPS-008 | Every example runs on macOS without SDL3, and the performance targets are in the docs |
| v0.5 | Linux native: REQ-GFX-008, REQ-TEXT-009 | Every test passes in Linux CI, and the examples run without SDL3 |
| v0.6 | Windows native: REQ-GFX-009, REQ-TEXT-008 | Every test passes in Windows CI, and the examples run without SDL3 |
| Later | REQ-FUT-001 to 009 | Decided when work starts |

## Notes

- Gaps accepted for each stage are listed in [limitations.md](limitations.md).
- v0.1: the acceptance criteria are met and `mise run test` passed in macOS CI on 2026-12-05 (commit 5b96a6d); released as v0.1.0.
- Linux and Windows are not run on SDL3 before their native backends (ADR-0006).
- Candidate for the window layer of the native backends (v0.4 to v0.6): `std::gfx` in the C3 standard library (from c3c 0.8.6; a port of RGFW 2.0). It opens windows and delivers input, clipboard, monitor and drag-and-drop events on macOS, Windows, X11, Wayland and WASM, and creates Metal layers, Vulkan surfaces and D3D swap chains, so it could replace SDL3 without adding a dependency. Missing as of 0.8.6: IME (only key-char events), window hit testing for drag and resize areas, title bar control. The source calls it experimental until 0.8.6. Evaluate it when v0.4 starts, against writing the window layer per OS.
