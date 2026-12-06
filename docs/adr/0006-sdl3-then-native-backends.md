# ADR-0006: SDL3 first, then native backends per OS

- Status: Accepted; the Windows renderer and the stages of Linux and Windows are superseded by ADR-0027
- Date: 2026-12-04

## Context

cubeui needs windows, input, IME, HiDPI and a GPU API on macOS, Linux and Windows. The final goal is a native platform layer and GPU API per OS, as in gpui. Building that first would take three platform layers and three renderers before any UI is drawn.

## Decision

- v0.1 uses SDL3 (windows, input, IME, SDL_GPU) behind cubeui's own platform and renderer interfaces; no SDL type appears in the public API
- The renderer interface takes batches of primitives (quads, shadows, glyphs, images, paths), shaped for the native backends
- Native backends replace SDL3 per OS: macOS (Cocoa, Metal) in v0.5, Linux (Wayland / X11, Vulkan) in v0.6, Windows (Win32, Direct3D 11) in v0.7
- macOS goes native first to check that the interfaces hold
- Linux and Windows are not run on SDL3 before their native backends
- Rejected: native backends from the start (too far from the first usable UI)
- Rejected: sokol_app and sokol_gfx (weak IME)
- Rejected: GLFW and OpenGL (weak IME, OpenGL deprecated on macOS)
- Rejected for Linux: OpenGL (worse with Wayland and HiDPI)
- Rejected for Windows: Direct3D 12 and Vulkan (several times the work of Direct3D 11 for a 2D UI)

## Consequences

- v0.1 to v0.5 run on macOS only
- Whether SDL3 is removed completely once every OS is native is TBD
- Which Linux display server comes first is TBD
