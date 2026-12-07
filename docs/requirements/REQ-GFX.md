# GFX requirements (Platform and renderer interfaces, backends, images, paths and custom drawing)

## REQ-GFX-001: Platform interface

| Item | Value |
|------|-------|
| ID | REQ-GFX-001 |
| Priority | Must |
| Stage | v0.1 |
| Status | Draft |

### Description

- Window, events and HiDPI behind an interface with qbui's own types (ADR-0006)
- The interface is shaped for the native backends that come later, not after SDL3

### Acceptance criteria

- [x] No SDL type appears in the public API of qbui (a `mise run check:*` task checks imports)

### Dependencies

- None

## REQ-GFX-002: Renderer interface

| Item | Value |
|------|-------|
| ID | REQ-GFX-002 |
| Priority | Must |
| Stage | v0.1 |
| Status | Draft |

### Description

- The renderer receives batches of primitives: quads, shadows, glyphs, images (and paths from REQ-GFX-006)

### Acceptance criteria

- [x] No SDL type appears in the public API of qbui (same check as REQ-GFX-001)

### Dependencies

- None

## REQ-GFX-003: SDL3 backend

| Item | Value |
|------|-------|
| ID | REQ-GFX-003 |
| Priority | Must |
| Stage | v0.1 |
| Status | Removed in v0.6 |

### Description

- Platform layer and renderer on SDL3 and SDL_GPU, in the member `backend/sdl3/`
- Removed in v0.6, once every OS had a native backend (macOS, Linux, Windows); kept here as the record of v0.1 to v0.5

### Acceptance criteria

- [x] `examples/hello` runs on macOS with the SDL3 backend

### Dependencies

- REQ-GFX-001
- REQ-GFX-002

## REQ-GFX-004: Rounded corners, borders and shadows in shaders

| Item | Value |
|------|-------|
| ID | REQ-GFX-004 |
| Priority | Must |
| Stage | v0.1 |
| Status | Draft |

### Description

- Drawn with signed distance fields in shaders

### Acceptance criteria

- [x] Headless renders of rounded corners, borders and shadows match reference images

### Dependencies

- REQ-GFX-002

## REQ-GFX-005: PNG images

| Item | Value |
|------|-------|
| ID | REQ-GFX-005 |
| Priority | Must |
| Stage | v0.1 |
| Status | Draft |

### Description

- Load and draw PNG images; decoding starts with a vendored stb_image (ADR-0011)

### Acceptance criteria

- [x] `examples/image` shows a PNG

### Dependencies

- REQ-GFX-002

## REQ-GFX-006: Vector paths

| Item | Value |
|------|-------|
| ID | REQ-GFX-006 |
| Priority | Should |
| Stage | v0.4 |
| Status | Draft |

### Description

- Stroke and fill paths (lines, quadratic and cubic curves, arcs), with the non-zero and even-odd rules
- Icons are rasterized on the CPU into the atlas and cached by shape and size; canvases are cut into triangles and drawn on the GPU (ADR-0023)

### Acceptance criteria

- [x] Headless renders of filled and stroked paths, through the atlas and through triangles, match reference images

### Dependencies

- REQ-GFX-002

## REQ-GFX-007: macOS native backend (Cocoa, Metal)

| Item | Value |
|------|-------|
| ID | REQ-GFX-007 |
| Priority | Must |
| Stage | v0.5 |
| Status | Draft |

### Description

- Platform layer on Cocoa and renderer on Metal, without SDL3
- The Cocoa window layer is qbui's own, not `std::gfx` (ADR-0026)

### Acceptance criteria

- [x] The same examples run on macOS without SDL3

### Dependencies

- REQ-GFX-001
- REQ-GFX-002

## REQ-GFX-008: Linux native backend (X11, Vulkan)

| Item | Value |
|------|-------|
| ID | REQ-GFX-008 |
| Priority | Should |
| Stage | v0.6 |
| Status | Draft |

### Description

- Platform layer on X11 with XIM for input methods, renderer on Vulkan shared with Windows, without SDL3 (ADR-0027)
- Runs on Wayland desktops through XWayland; a native Wayland layer comes later

### Acceptance criteria

- [x] The Vulkan renderer draws the headless reference images on Linux (lavapipe), custom shaders included
- [x] The same examples run on Linux without SDL3 (each draws a frame in Linux CI under Xvfb)

### Dependencies

- REQ-GFX-007

## REQ-GFX-009: Windows native backend (Win32, Vulkan)

| Item | Value |
|------|-------|
| ID | REQ-GFX-009 |
| Priority | Should |
| Stage | v0.6 |
| Status | Draft |

### Description

- Platform layer on Win32 with IMM for input methods, renderer on the Vulkan renderer shared with Linux, without SDL3 (ADR-0027)
- `libs/backend/windows/` is the default on Windows: windows with per-monitor pixel density (dark title bars as the apps theme is), pointer, wheel and keys, typed text and input methods (IMM), the clipboard, cursors, window areas for frameless windows, and the apps theme from the registry, followed while running

### Acceptance criteria

- [x] The same examples run on Windows without SDL3 (each draws a frame in Windows CI)

### Dependencies

- REQ-GFX-007

## REQ-GFX-010: Headless rendering

| Item | Value |
|------|-------|
| ID | REQ-GFX-010 |
| Priority | Should |
| Stage | v0.1 |
| Status | Draft |

### Description

- Render to an image without a window, for tests

### Acceptance criteria

- [x] Image comparison tests with headless rendering run in CI

### Dependencies

- REQ-GFX-002

## REQ-GFX-011: Icons

| Item | Value |
|------|-------|
| ID | REQ-GFX-011 |
| Priority | Should |
| Stage | v0.4 |
| Status | Draft |

### Description

- `cx.icon(icon, style)` draws an icon with `.color` and `.w` / `.h` from its style; icons read a subset of SVG (paths and fills) (ADR-0010)
- Icons load from a file (`app.load_icon`) or a string (`app.icon($embed(...))`), and an enum whose values hold SVG text names a set of icons (ADR-0025)
- `qbui::IconName` holds the few icons qbui itself uses (check, close, chevrons and similar)

### Acceptance criteria

- [x] Headless renders of one SVG with different colors and sizes match reference images
- [x] `cx.icon(IconName.CHECK)` and an icon of an application's own enum draw (headless render)

### Dependencies

- REQ-GFX-006

## REQ-GFX-012: Canvas element

| Item | Value |
|------|-------|
| ID | REQ-GFX-012 |
| Priority | Should |
| Stage | v0.4 |
| Status | Draft |

### Description

- `cx.canvas(style, &T.draw[, arg])` calls a method of the rendering entity after layout with a `Canvas` the size of the element; it builds paths (`move_to`, `line_to`, `curve_to`, `arc`, `close`), fills and strokes them, and draws rectangles and text

### Acceptance criteria

- [x] `examples/chart` draws a line chart, and its headless render matches a reference image

### Dependencies

- REQ-GFX-006
- REQ-TEXT-003

## REQ-GFX-013: Custom shader element

| Item | Value |
|------|-------|
| ID | REQ-GFX-013 |
| Priority | Should |
| Stage | v0.5 |
| Status | Draft |

### Description

- Users fill an element with their own fragment shader written in Slang, with parameters (ADR-0009)
- Users who write shaders need Slang; users who do not, do not
- A shader includes `tools/shaders/qbui.slang` and defines `float4 custom(ShaderInput input)`, which gets the element's uv, size, the App time and two `float4` parameters; qbui rounds the corners and clips around it
- `mise run shaders` (or the same `slangc` commands) turns it into a `ShaderSource`; `app.shader(source)` adds it and `cx.shader(shader, style, a:, b:, animated:)` draws it

### Acceptance criteria

- [x] `examples/shader` shows a gradient that changes over time, and its headless render at a fixed time (REQ-ANIM-008) matches a reference image
- [x] It works with the SDL3 backend and the macOS native backend (the same reference image in both backends' tests)

### Dependencies

- REQ-GFX-002

## REQ-GFX-014: Window options

| Item | Value |
|------|-------|
| ID | REQ-GFX-014 |
| Priority | Should |
| Stage | v0.1 |
| Status | Draft |

### Description

- `WindowOptions` in qbui, written as a struct literal: title, size, minimum size, `fixed_size`, `transparent`, `always_on_top`, `titlebar`
- Every field's zero value is the default (C3 has no field defaults), so options are named to be off by default

### Acceptance criteria

- [x] The examples open their windows with `WindowOptions` (`c3ro build -p hello`, `-p counter`, `-p frameless`)

### Dependencies

- REQ-GFX-001

## REQ-GFX-015: Frameless windows

| Item | Value |
|------|-------|
| ID | REQ-GFX-015 |
| Priority | Should |
| Stage | v0.1 |
| Status | Draft |

### Description

- `titlebar = NONE` opens a window without a frame
- Elements with `.drag` move the window; the edges of a resizable frameless window resize it

### Acceptance criteria

- [x] Drag areas cover their children and nothing else (unit test)
- [x] Edges map to the right resize handles (unit test)
- [x] In `examples/frameless` the top bar moves the window and the edges resize it

### Dependencies

- REQ-GFX-014, REQ-INPUT-001

## REQ-GFX-016: macOS transparent title bar and traffic lights

| Item | Value |
|------|-------|
| ID | REQ-GFX-016 |
| Priority | Should |
| Stage | v0.1 |
| Status | Draft |

### Description

- `titlebar = TRANSPARENT` hides the title, makes the title bar transparent and extends the content under it, keeping the traffic lights
- The app can place the traffic lights

### Acceptance criteria

- [x] `examples/counter` shows its content under a transparent title bar with the traffic lights
- [x] The traffic lights can be placed at a given position

### Dependencies

- REQ-GFX-014
