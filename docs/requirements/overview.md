# Requirements: qbui

## Overview

qbui is a GPU-accelerated UI library for [C3](https://c3-lang.org), in the spirit of gpui. It aims to be fast and lightweight, run on several platforms, and be easy to write, maintain and debug. Application state lives in entities reached through handles, views build an element tree each time they render, and styles are written in a Tailwind-like way with C3 macros.

- **Easy to write**: little code to declare a UI; Tailwind-like styles and element macros
- **Easy to maintain**: the flow from state to drawing is easy to follow; one-way dependencies between modules
- **Easy to debug**: the element tree, layout, entity state and messages can be observed
- **Light and fast**: a small binary, few dependencies, GPU drawing
- **Cross-platform**: one code base for several operating systems

Decisions and their reasons are recorded in `docs/adr/`.

## Scope

### In scope

- App, entities, element tree, frame loop, background tasks and timers (`REQ-CORE`)
- Tailwind-like styles, element macros, flex layout, themes (`REQ-STYLE`)
- Fonts, shaping, glyph drawing, text input and IME (`REQ-TEXT`)
- Pointer, keyboard, scrolling, focus, shortcuts (`REQ-INPUT`)
- Platform and renderer interfaces, SDL3 backend then native backends, images, paths, icons, canvas, custom shaders (`REQ-GFX`)
- Animation (`REQ-ANIM`)
- Debugging and inspection (`REQ-DBG`)
- Building blocks for a text editor, toward a code editor written with qbui (`REQ-EDIT`)
- What qbed, a code editor written with qbui, finds missing: highlighter state, bundled icons, child processes and file watching, docking by drag, a more readable inspector, a language server client, toasts (`REQ-APP`)
- Components for an AI agent's chat and for media editors, such as shimmers, a chat transcript, streaming Markdown, scrubbers, a curve editor and a timeline (`REQ-KIT`)
- Signals, derived values, effects and resources, written with methods in place of closures (`REQ-CORE`, v0.10)
- Charts (`REQ-KIT`, v0.10)
- synx, a coroutine library independent of qbui that qbui is the first user of (`REQ-SYNX`)
- e3ct, a library independent of qbui that makes failure, ownership and temporary lifetimes visible, with checks in debug builds (`REQ-E3CT`)
- Workspace, tasks, tests, CI, distribution, documentation (`REQ-OPS`)
- C3 language version: c3c 0.8.x (0.8.6 pinned in `mise.toml`)
- Platforms: macOS first; Linux and Windows x64 with their native backends (v0.6)
- Reference environment for testing: macOS on Apple Silicon (aarch64)

### Out of scope

Planned for later (`REQ-FUT`): mobile, Web, accessibility, hot reload.

## Requirements

| ID | Title | Priority | Stage | Status |
|----|-------|----------|-------|--------|
| REQ-CORE-001 | App and window lifecycle | Must | v0.1 | Draft |
| REQ-CORE-002 | Entity handles | Must | v0.1 | Draft |
| REQ-CORE-003 | View render and element tree | Must | v0.1 | Draft |
| REQ-CORE-004 | Events as messages to entities | Must | v0.1 | Draft |
| REQ-CORE-005 | No drawing when nothing changed | Should | v0.1 | Draft |
| REQ-CORE-006 | One context type | Must | v0.1 | Draft |
| REQ-CORE-007 | Re-entrant updates are queued | Must | v0.1 | Draft |
| REQ-CORE-008 | Background tasks | Must | v0.2 | Draft |
| REQ-CORE-009 | Timers | Should | v0.2 | Draft |
| REQ-CORE-010 | Nested views | Should | v0.1 | Draft |
| REQ-CORE-011 | Views render again when what they read changes | Must | v0.2 | Draft |
| REQ-CORE-012 | Global state | Should | v0.2 | Draft |
| REQ-CORE-013 | Multiple windows | Should | v0.4 | Draft |
| REQ-CORE-014 | Signals | Should | v0.10 | Draft |
| REQ-CORE-015 | Derived values and effects | Should | v0.10 | Draft |
| REQ-CORE-016 | Watched regions | Could | v0.10 | Draft |
| REQ-CORE-017 | Resources | Should | v0.10 | Draft |
| REQ-CORE-018 | Coroutines in an app | Could | v0.10 | Draft |
| REQ-STYLE-001 | Tailwind-like style properties | Must | v0.1 | Draft |
| REQ-STYLE-002 | Element tree macros | Must | v0.1 | Draft |
| REQ-STYLE-003 | Flex layout | Must | v0.1 | Draft |
| REQ-STYLE-004 | Hover styles | Should | v0.1 | Draft |
| REQ-STYLE-005 | Theme tokens | Should | v0.1 | Draft |
| REQ-STYLE-006 | Theme switching at run time | Should | v0.3 | Draft |
| REQ-TEXT-001 | Font loading | Must | v0.1 | Draft |
| REQ-TEXT-002 | Glyph atlas | Must | v0.1 | Draft |
| REQ-TEXT-003 | Latin and Japanese text, line wrapping | Must | v0.1 | Draft |
| REQ-TEXT-004 | Fallback fonts | Should | v0.2 | Draft |
| REQ-TEXT-005 | Text input field | Must | v0.2 | Draft |
| REQ-TEXT-006 | IME | Must | v0.2 | Draft |
| REQ-TEXT-007 | macOS native text (CoreText) | Should | v0.5 | Draft |
| REQ-TEXT-008 | Windows native text (DirectWrite) | Should | v0.6 | Draft |
| REQ-TEXT-009 | Linux native text (HarfBuzz, FreeType, fontconfig) | Should | v0.6 | Draft |
| REQ-INPUT-001 | Pointer hit testing | Must | v0.1 | Draft |
| REQ-INPUT-002 | Scrolling | Must | v0.1 | Draft |
| REQ-INPUT-003 | Keyboard input and focus | Must | v0.1 (key events), v0.2 (focus) | Draft |
| REQ-INPUT-004 | Focus navigation | Should | v0.2 | Draft |
| REQ-INPUT-005 | Shortcuts | Should | v0.2 | Draft |
| REQ-INPUT-006 | Drag and drop | Should | v0.4 | Draft |
| REQ-INPUT-007 | Element handlers for every kind of input | Should | v0.4 | Draft |
| REQ-INPUT-008 | Relative pointer motion while dragging | Should | v0.9 | Draft |
| REQ-GFX-001 | Platform interface | Must | v0.1 | Draft |
| REQ-GFX-002 | Renderer interface | Must | v0.1 | Draft |
| REQ-GFX-003 | SDL3 backend | Must | v0.1 | Removed in v0.6 |
| REQ-GFX-004 | Rounded corners, borders and shadows in shaders | Must | v0.1 | Draft |
| REQ-GFX-005 | PNG images | Must | v0.1 | Draft |
| REQ-GFX-006 | Vector paths | Should | v0.4 | Draft |
| REQ-GFX-007 | macOS native backend (Cocoa, Metal) | Must | v0.5 | Draft |
| REQ-GFX-008 | Linux native backend (X11, Vulkan) | Should | v0.6 | Draft |
| REQ-GFX-009 | Windows native backend (Win32, Vulkan) | Should | v0.6 | Draft |
| REQ-GFX-010 | Headless rendering | Should | v0.1 | Draft |
| REQ-GFX-011 | Icons | Should | v0.4 | Draft |
| REQ-GFX-012 | Canvas element | Should | v0.4 | Draft |
| REQ-GFX-013 | Custom shader element | Should | v0.5 | Draft |
| REQ-GFX-014 | Window options | Should | v0.1 | Draft |
| REQ-GFX-015 | Frameless windows | Should | v0.1 | Draft |
| REQ-GFX-016 | macOS transparent title bar and traffic lights | Should | v0.1 | Draft |
| REQ-ANIM-001 | Frame time and continuous drawing while animating | Must | v0.3 | Draft |
| REQ-ANIM-002 | Style transitions | Must | v0.3 | Draft |
| REQ-ANIM-003 | Easing | Must | v0.3 | Draft |
| REQ-ANIM-004 | Springs | Should | v0.3 | Draft |
| REQ-ANIM-005 | Timelines | Should | v0.3 | Draft |
| REQ-ANIM-006 | Enter and exit animations | Should | v0.3 | Draft |
| REQ-ANIM-007 | Layout animations | Could | v0.3 | Draft |
| REQ-ANIM-008 | Controllable time | Must | v0.3 | Draft |
| REQ-DBG-001 | Layout overlay | Must | v0.1 | Draft |
| REQ-DBG-002 | Element tree dump | Must | v0.1 | Draft |
| REQ-DBG-003 | Frame statistics | Must | v0.1 | Draft |
| REQ-DBG-004 | Entity list and state | Should | v0.4 | Draft |
| REQ-DBG-005 | Message log | Should | v0.4 | Draft |
| REQ-DBG-006 | Source location of elements | Should | v0.4 | Draft |
| REQ-DBG-007 | In-app inspector | Should | v0.4 | Draft |
| REQ-DBG-008 | Debug features left out of release builds | Must | v0.1 | Draft |
| REQ-OPS-001 | c3ro workspace | Must | v0.1 | Draft |
| REQ-OPS-002 | mise tools and tasks | Must | v0.1 | Draft |
| REQ-OPS-003 | Boundary checks | Must | v0.1 | Draft |
| REQ-OPS-004 | CI | Must | v0.1 | Draft |
| REQ-OPS-005 | Usable as a c3ro git dependency | Must | v0.1 | Draft |
| REQ-OPS-006 | API documentation and standalone examples | Must | v0.1 | Draft |
| REQ-OPS-007 | Benchmarks | Should | v0.1 | Draft |
| REQ-OPS-008 | Performance targets | Should | v0.4 | Draft |
| REQ-OPS-009 | Libraries for plain c3c in releases | Should | v0.2 | Draft |
| REQ-EDIT-001 | Styled text runs | Must | v0.7 | Draft |
| REQ-EDIT-002 | Text layout queries | Must | v0.7 | Draft |
| REQ-EDIT-003 | Rendering only the visible rows | Must | v0.7 | Draft |
| REQ-EDIT-004 | Scroll position control | Must | v0.7 | Draft |
| REQ-EDIT-005 | Popup layer | Must | v0.7 | Draft |
| REQ-EDIT-006 | Multi-line text editing | Must | v0.7 | Draft |
| REQ-EDIT-007 | Text buffer | Must | v0.7 | Draft |
| REQ-EDIT-008 | Native menus | Must | v0.7 | Draft |
| REQ-EDIT-009 | File dialogs and closing windows | Must | v0.7 | Draft |
| REQ-EDIT-010 | Color emoji | Should | v0.7 | Draft |
| REQ-EDIT-011 | Font features | Should | v0.7 | Draft |
| REQ-EDIT-012 | Shaping cache | Should | v0.7 | Draft |
| REQ-EDIT-013 | Bidirectional text | Should | v0.7 | Draft |
| REQ-EDIT-014 | Shader effects over a subtree | Should | v0.7 | Draft |
| REQ-EDIT-015 | Basic component library | Should | v0.7 | Draft |
| REQ-EDIT-016 | Richer style properties (gradients) | Should | v0.7 | Draft |
| REQ-EDIT-017 | Split panes and docked panels | Should | v0.7 | Draft |
| REQ-APP-001 | Highlighters with document state | Must | v0.8 | Draft |
| REQ-APP-002 | Bundled icon set | Should | v0.8 | Draft |
| REQ-APP-003 | Child processes, pipes and file watching | Should | v0.8 | Draft |
| REQ-APP-004 | Docking by drag | Should | v0.8 | Draft |
| REQ-APP-005 | Inspector as readable as a browser's | Should | v0.8 | Draft |
| REQ-APP-006 | Language server client | Should | v0.8 | Draft |
| REQ-APP-007 | Toasts | Should | v0.8 | Draft |
| REQ-KIT-001 | Loading indicators: shimmer, skeleton, spinner and progress | Must | v0.9 | Draft |
| REQ-KIT-002 | Collapsible sections | Must | v0.9 | Draft |
| REQ-KIT-003 | Scrubbers: numbers changed by dragging, for one value and for several axes | Must | v0.9 | Draft |
| REQ-KIT-004 | Chat transcript | Must | v0.9 | Draft |
| REQ-KIT-005 | Prompt input | Must | v0.9 | Draft |
| REQ-KIT-006 | Tool call cards | Should | v0.9 | Draft |
| REQ-KIT-007 | Markdown that can stream | Should | v0.9 | Draft |
| REQ-KIT-008 | Diff view | Should | v0.9 | Draft |
| REQ-KIT-009 | Range sliders and knobs | Should | v0.9 | Draft |
| REQ-KIT-010 | Color picker and gradient editor | Should | v0.9 | Draft |
| REQ-KIT-011 | Property inspector | Should | v0.9 | Draft |
| REQ-KIT-012 | Pan and zoom view | Must | v0.9 | Draft |
| REQ-KIT-013 | Curve editor | Should | v0.9 | Draft |
| REQ-KIT-014 | Timeline | Should | v0.9 | Draft |
| REQ-KIT-015 | Level meters and waveforms | Could | v0.9 | Draft |
| REQ-KIT-016 | Node editor | Could | v0.9 | Draft |
| REQ-KIT-017 | Charts | Could | v0.10 | Draft |
| REQ-SYNX-001 | Coroutines | Should | v0.10 | Draft |
| REQ-SYNX-002 | Waiting | Should | v0.10 | Draft |
| REQ-E3CT-001 | Absent values | Should | v0.10 | Draft |
| REQ-E3CT-002 | Owned values | Should | v0.10 | Draft |
| REQ-E3CT-003 | Temporary lifetimes | Should | v0.10 | Draft |
| REQ-E3CT-004 | qbui on e3ct | Should | v0.11 | Draft |
| REQ-FUT-001 | Mobile (iOS, Android) | Could | later | Draft |
| REQ-FUT-002 | Web (WASM, WebGPU) | Could | later | Draft |
| REQ-FUT-003 | Widget library (moved to REQ-EDIT-015) | - | - | Moved |
| REQ-FUT-004 | Multiple windows (moved to REQ-CORE-013) | - | - | Moved |
| REQ-FUT-005 | Accessibility | Could | later | Draft |
| REQ-FUT-006 | Hot reload | Could | later | Draft |
| REQ-FUT-007 | Bundled icon set (moved to REQ-APP-002) | - | - | Moved |
| REQ-FUT-008 | Chart widgets (moved to REQ-KIT-017) | - | - | Moved |
| REQ-FUT-009 | General async library (moved to REQ-SYNX-001, 002) | - | - | Moved |
| REQ-FUT-010 | Docking by drag (moved to REQ-APP-004) | - | - | Moved |

## Open questions

- Add a Tailwind-like string notation for styles, if C3 macros can check it at compile time
- Final names of the `libs/flex/` and `libs/text/` members when they are split out
