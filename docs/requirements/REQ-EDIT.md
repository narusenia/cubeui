# EDIT requirements (Building blocks for a text editor)

## REQ-EDIT-001: Styled text runs

| Item | Value |
|------|-------|
| ID | REQ-EDIT-001 |
| Priority | Must |
| Stage | v0.7 |
| Status | Draft |

### Description

- One text element holds runs with their own color, weight, style, underline and background, for syntax highlighting
- Runs share the line layout and wrapping of one text

### Acceptance criteria

- [x] Headless render of a line with several colored runs matches a reference image (`cx.styled_text`)

### Dependencies

- REQ-TEXT-003

## REQ-EDIT-002: Text layout queries

| Item | Value |
|------|-------|
| ID | REQ-EDIT-002 |
| Priority | Must |
| Stage | v0.7 |
| Status | Draft |

### Description

- Public queries on laid-out text: the byte at a point, the position and line of a byte, line boxes, and the caret rectangle
- The same queries `TextField` uses inside, so applications can build their own editors

### Acceptance criteria

- [x] Unit tests map points to bytes and back on wrapped Latin and Japanese text (`text::Layout`, `App.layout_text`)

### Dependencies

- REQ-TEXT-003

## REQ-EDIT-003: Rendering only the visible rows

| Item | Value |
|------|-------|
| ID | REQ-EDIT-003 |
| Priority | Must |
| Stage | v0.7 |
| Status | Draft |

### Description

- A list element that asks for rows by index and renders only those inside the viewport, for rows of one height and later of known heights
- Scrolling through 100 000 rows keeps the frame within the performance targets (REQ-OPS-008)

### Acceptance criteria

- [x] A benchmark scrolls 100 000 rows of text within the frame target (`cx.@uniform_list`, `mise run bench`)

### Dependencies

- REQ-INPUT-002
- REQ-OPS-008

## REQ-EDIT-004: Scroll position control

| Item | Value |
|------|-------|
| ID | REQ-EDIT-004 |
| Priority | Must |
| Stage | v0.7 |
| Status | Draft |

### Description

- Read and set the scroll offset of a scrolling element, and scroll so a rectangle (a caret) comes into view

### Acceptance criteria

- [x] Unit test: scrolling a caret into view moves the offset by the least needed (`Scroll.reveal`)

### Dependencies

- REQ-INPUT-002

## REQ-EDIT-005: Popup layer

| Item | Value |
|------|-------|
| ID | REQ-EDIT-005 |
| Priority | Must |
| Stage | v0.7 |
| Status | Draft |

### Description

- Elements drawn above the tree and outside the flow, placed next to an anchor element and kept inside the window
- Closed by a click outside or Escape when asked; for completion lists, hover information, context menus and tooltips

### Acceptance criteria

- [x] `examples/editor` shows a completion list under the caret that flips above it near the bottom edge

### Dependencies

- REQ-STYLE-003
- REQ-INPUT-007

## REQ-EDIT-006: Multi-line text editing

| Item | Value |
|------|-------|
| ID | REQ-EDIT-006 |
| Priority | Must |
| Stage | v0.7 |
| Status | Draft |

### Description

- Building blocks for a code editor: several carets and selections, soft wrapping, tab width, monospace metrics, line numbers
- Uses REQ-EDIT-001 to 004 and the element focus and key handlers of REQ-INPUT-007

### Acceptance criteria

- [x] `examples/editor` edits a file with several carets, soft wrapping and undo (`kit::Editor`)

### Dependencies

- REQ-EDIT-001
- REQ-EDIT-002
- REQ-EDIT-003
- REQ-EDIT-004
- REQ-EDIT-007

## REQ-EDIT-007: Text buffer

| Item | Value |
|------|-------|
| ID | REQ-EDIT-007 |
| Priority | Must |
| Stage | v0.7 |
| Status | Draft |

### Description

- A rope or piece table with undo and redo, in a workspace member of its own that does not import qbui, like `flex` and `text`
- Line and byte lookups in logarithmic time

### Acceptance criteria

- [x] Unit tests edit a large buffer and look lines up within limits: 10 MiB in at least 200 000 lines, edited 10 000 times, after which a lookup visits at most 64 nodes (`libs/rope/`)

### Dependencies

- None

## REQ-EDIT-008: Native menus

| Item | Value |
|------|-------|
| ID | REQ-EDIT-008 |
| Priority | Must |
| Stage | v0.7 |
| Status | Draft |

### Description

- The menu bar and context menus, with items bound to handlers and key chords: native on macOS (with the standard app menu and Cmd+Q) and Windows, drawn in the window by the kit's `MenuBar` on Linux

### Acceptance criteria

- [x] `examples/editor` has an Edit and a View menu and a context menu
- [x] `examples/editor` has a File menu (with REQ-EDIT-009)

### Dependencies

- REQ-GFX-007

## REQ-EDIT-009: File dialogs and closing windows

| Item | Value |
|------|-------|
| ID | REQ-EDIT-009 |
| Priority | Must |
| Stage | v0.7 |
| Status | Draft |

### Description

- System open and save dialogs
- A close request the application can refuse (unsaved changes), and the edited mark in the window title

### Acceptance criteria

- [x] `examples/editor` asks before closing with unsaved changes

### Dependencies

- REQ-CORE-013

## REQ-EDIT-010: Color emoji

| Item | Value |
|------|-------|
| ID | REQ-EDIT-010 |
| Priority | Should |
| Stage | v0.7 |
| Status | Draft |

### Description

- Color glyphs (Apple Color Emoji and the like) through an RGBA atlas

### Acceptance criteria

- [x] Headless render of text with emoji matches a reference image

### Dependencies

- REQ-TEXT-002

## REQ-EDIT-011: Font features

| Item | Value |
|------|-------|
| ID | REQ-EDIT-011 |
| Priority | Should |
| Stage | v0.7 |
| Status | Draft |

### Description

- OpenType features per text (ligatures on and off, tabular numbers) and tab stops

### Acceptance criteria

- [x] Headless renders with ligatures on and off match reference images

### Dependencies

- REQ-TEXT-003

## REQ-EDIT-012: Shaping cache

| Item | Value |
|------|-------|
| ID | REQ-EDIT-012 |
| Priority | Should |
| Stage | v0.7 |
| Status | Draft |

### Description

- Lines whose text and style did not change keep their shaping from the previous frame
- Since v0.5 each font chain keeps up to 4096 shaped lines (`Font.shape`); this requirement adds the count the acceptance test needs and keeps the cache fit for the editor's many lines

### Acceptance criteria

- [x] The benchmark of REQ-EDIT-003 shapes only changed lines (counted in a test: `Font.shapes`)

### Dependencies

- REQ-EDIT-003

## REQ-EDIT-013: Bidirectional text

| Item | Value |
|------|-------|
| ID | REQ-EDIT-013 |
| Priority | Should |
| Stage | v0.7 |
| Status | Draft |

### Description

- Right-to-left runs are reordered by the Unicode bidirectional algorithm

### Acceptance criteria

- [x] Unit test: mixed Hebrew and Latin lines are reordered as the algorithm says

### Dependencies

- REQ-TEXT-003

## REQ-EDIT-014: Shader effects over a subtree

| Item | Value |
|------|-------|
| ID | REQ-EDIT-014 |
| Priority | Should |
| Stage | v0.7 |
| Status | Draft |

### Description

- A shader element with children: `cx.@shader(effect, style) { ... };` draws its children into an offscreen texture first, and the shader reads that texture (such as `content(uv)` in `tools/shaders/qbui.slang`), in the spirit of HTML in Canvas
- Placed at the root, it is an effect over the whole window; placed lower, an effect over that part only, like a CSS filter
- Layout and pointer input stay with the children; the shader changes only how they look, so effects that move pixels do not move where clicks land

### Acceptance criteria

- [x] An example blurs or tints a panel whose buttons still take clicks, and its headless render matches a reference image on every backend
- [x] The offscreen texture follows the subtree's size and the window's scale, and is not made again while they stay the same

### Dependencies

- REQ-GFX-013

## REQ-EDIT-015: Basic component library

| Item | Value |
|------|-------|
| ID | REQ-EDIT-015 |
| Priority | Should |
| Stage | v0.7 |
| Status | Draft |

### Description

- The components applications and the editor build on: button, checkbox, radio buttons, switch, slider, select, list, tabs, tooltip, dialog, with the existing text field
- Built from qbui's own elements and the theme, so they follow light and dark themes and transitions
- In the kit (`libs/kit/`, module `qbui::kit`), on the core's public API only (ADR-0029)
- Moved here from REQ-FUT-003 so the editor stage builds the library it needs

### Acceptance criteria

- [x] Buttons (default, primary, danger, ghost; disabled), checkbox, radio group, switch, slider, select, list box, tabs, tooltip and dialog, each focusable with the theme's focus color
- [x] Keys: Enter and Space press a button; Space toggles a checkbox or a switch; Up and Down choose in a radio group, a select and a list box (Home and End too); Left and Right change tabs and move a slider; Escape closes a select's list and a dialog
- [x] Unit tests drive each component with these keys, and `examples/components` shows them all in light and dark themes

### Dependencies

- REQ-EDIT-005

## REQ-EDIT-016: Richer style properties

| Item | Value |
|------|-------|
| ID | REQ-EDIT-016 |
| Priority | Should |
| Stage | v0.7 |
| Status | Draft |

### Description

- Gradient backgrounds as style fields: `.bg_gradient = linear_gradient(angle, stops)` and radial gradients, with color stops, clipped by corner radius and border like a plain `.bg`
- Further properties the component library needs, decided when work starts (candidates: several and inset shadows, borders per side, element opacity)
- Drawn by the built-in quad shader on every backend, not by custom shaders, and animated by style transitions like other colors

### Acceptance criteria

- [x] `examples/style` shows linear and radial gradients with rounded corners, and their headless renders match reference images on every backend
- [x] A transition between two gradients with the same number of stops moves their colors smoothly

### Dependencies

- REQ-STYLE-001, REQ-GFX-004

## REQ-EDIT-017: Split panes and docked panels

| Item | Value |
|------|-------|
| ID | REQ-EDIT-017 |
| Priority | Should |
| Stage | v0.7 |
| Status | Draft |

### Description

- Split panes in rows and columns, with splitters dragged to resize them between minimum sizes
- Docked panels at places the application sets in code (left, right, bottom), each with tabs, that can be collapsed and opened again
- Components in the kit, like `TextField`, built from qbui's own elements and the theme
- Moving tabs between places by dragging and detaching panels into windows come in v0.8 (REQ-APP-004)

### Acceptance criteria

- [x] `examples/editor` has a sidebar, the editor and a bottom panel, resized by dragging the splitters, with the sidebar collapsed and opened again
- [x] Unit test: dragging a splitter keeps both panes at or above their minimum sizes

### Dependencies

- REQ-EDIT-015
