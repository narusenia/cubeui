# GFX requirements (Platform and renderer interfaces, backends, images, paths and custom drawing)

## REQ-GFX-001: Platform interface

| Item | Value |
|------|-------|
| ID | REQ-GFX-001 |
| Priority | Must |
| Stage | v0.1 |
| Status | Draft |

### Description

- Window, events and HiDPI behind an interface with cubeui's own types (ADR-0006)
- The interface is shaped for the native backends that come later, not after SDL3

### Acceptance criteria

- [x] No SDL type appears in the public API of cubeui (a `mise run check:*` task checks imports)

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

- [x] No SDL type appears in the public API of cubeui (same check as REQ-GFX-001)

### Dependencies

- None

## REQ-GFX-003: SDL3 backend

| Item | Value |
|------|-------|
| ID | REQ-GFX-003 |
| Priority | Must |
| Stage | v0.1 |
| Status | Draft |

### Description

- Platform layer and renderer on SDL3 and SDL_GPU, in the member `backend/sdl3/`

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

- [ ] Headless renders of rounded corners, borders and shadows match reference images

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

- [ ] `examples/image` shows a PNG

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

- Stroke and fill paths

### Acceptance criteria

- [ ] Headless renders of paths match reference images

### Dependencies

- REQ-GFX-002

## REQ-GFX-007: macOS native backend (Cocoa, Metal)

| Item | Value |
|------|-------|
| ID | REQ-GFX-007 |
| Priority | Must |
| Stage | v0.4 |
| Status | Draft |

### Description

- Platform layer on Cocoa and renderer on Metal, without SDL3

### Acceptance criteria

- [ ] The same examples run on macOS without SDL3

### Dependencies

- REQ-GFX-001
- REQ-GFX-002

## REQ-GFX-008: Linux native backend (Wayland / X11, Vulkan)

| Item | Value |
|------|-------|
| ID | REQ-GFX-008 |
| Priority | Should |
| Stage | v0.5 |
| Status | Draft |

### Description

- Platform layer on Wayland and X11, renderer on Vulkan, without SDL3; which display server comes first is TBD

### Acceptance criteria

- [ ] The same examples run on Linux without SDL3

### Dependencies

- REQ-GFX-007

## REQ-GFX-009: Windows native backend (Win32, D3D11)

| Item | Value |
|------|-------|
| ID | REQ-GFX-009 |
| Priority | Should |
| Stage | v0.6 |
| Status | Draft |

### Description

- Platform layer on Win32, renderer on Direct3D 11, without SDL3

### Acceptance criteria

- [ ] The same examples run on Windows without SDL3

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

- [ ] Image comparison tests with headless rendering run in CI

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

- An icon element reads a subset of SVG (paths and fills) and draws it with color and size from styles (ADR-0010)

### Acceptance criteria

- [ ] Headless renders of one SVG with different colors and sizes match reference images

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

- Inside an element's rectangle, a draw function (a function plus a handle) draws paths, shapes and text, for charts and similar

### Acceptance criteria

- [ ] `examples/chart` draws a line chart, and its headless render matches a reference image

### Dependencies

- REQ-GFX-006
- REQ-TEXT-003

## REQ-GFX-013: Custom shader element

| Item | Value |
|------|-------|
| ID | REQ-GFX-013 |
| Priority | Should |
| Stage | v0.4 |
| Status | Draft |

### Description

- Users fill an element with their own fragment shader written in Slang, with parameters (ADR-0009)
- Users who write shaders need Slang; users who do not, do not

### Acceptance criteria

- [ ] `examples/shader` shows a gradient that changes over time, and its headless render at a fixed time (REQ-ANIM-008) matches a reference image
- [ ] It works with the SDL3 backend and the macOS native backend

### Dependencies

- REQ-GFX-002
