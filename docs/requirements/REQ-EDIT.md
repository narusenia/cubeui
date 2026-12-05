# EDIT requirements (Building blocks for a text editor)

## REQ-EDIT-001: Styled text runs

| Item | Value |
|------|-------|
| ID | REQ-EDIT-001 |
| Priority | Must |
| Stage | v0.8 |
| Status | Draft |

### Description

- One text element holds runs with their own color, weight, style, underline and background, for syntax highlighting
- Runs share the line layout and wrapping of one text

### Acceptance criteria

- [ ] Headless render of a line with several colored runs matches a reference image

### Dependencies

- REQ-TEXT-003

## REQ-EDIT-002: Text layout queries

| Item | Value |
|------|-------|
| ID | REQ-EDIT-002 |
| Priority | Must |
| Stage | v0.8 |
| Status | Draft |

### Description

- Public queries on laid-out text: the byte at a point, the position and line of a byte, line boxes, and the caret rectangle
- The same queries `TextField` uses inside, so applications can build their own editors

### Acceptance criteria

- [ ] Unit tests map points to bytes and back on wrapped Latin and Japanese text

### Dependencies

- REQ-TEXT-003

## REQ-EDIT-003: Rendering only the visible rows

| Item | Value |
|------|-------|
| ID | REQ-EDIT-003 |
| Priority | Must |
| Stage | v0.8 |
| Status | Draft |

### Description

- A list element that asks for rows by index and renders only those inside the viewport, for rows of one height and later of known heights
- Scrolling through 100 000 rows keeps the frame within the performance targets (REQ-OPS-008)

### Acceptance criteria

- [ ] A benchmark scrolls 100 000 rows of text within the frame target

### Dependencies

- REQ-INPUT-002
- REQ-OPS-008

## REQ-EDIT-004: Scroll position control

| Item | Value |
|------|-------|
| ID | REQ-EDIT-004 |
| Priority | Must |
| Stage | v0.8 |
| Status | Draft |

### Description

- Read and set the scroll offset of a scrolling element, and scroll so a rectangle (a caret) comes into view

### Acceptance criteria

- [ ] Unit test: scrolling a caret into view moves the offset by the least needed

### Dependencies

- REQ-INPUT-002

## REQ-EDIT-005: Popup layer

| Item | Value |
|------|-------|
| ID | REQ-EDIT-005 |
| Priority | Must |
| Stage | v0.8 |
| Status | Draft |

### Description

- Elements drawn above the tree and outside the flow, placed next to an anchor element and kept inside the window
- Closed by a click outside or Escape when asked; for completion lists, hover information, context menus and tooltips

### Acceptance criteria

- [ ] `examples/editor` shows a completion list under the caret that flips above it near the bottom edge

### Dependencies

- REQ-STYLE-003
- REQ-INPUT-007

## REQ-EDIT-006: Multi-line text editing

| Item | Value |
|------|-------|
| ID | REQ-EDIT-006 |
| Priority | Must |
| Stage | v0.8 |
| Status | Draft |

### Description

- Building blocks for a code editor: several carets and selections, soft wrapping, tab width, monospace metrics, line numbers
- Uses REQ-EDIT-001 to 004 and the element focus and key handlers of REQ-INPUT-007

### Acceptance criteria

- [ ] `examples/editor` edits a file with several carets, soft wrapping and undo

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
| Stage | v0.8 |
| Status | Draft |

### Description

- A rope or piece table with undo and redo, in a workspace member of its own that does not import cubeui, like `flex` and `text`
- Line and byte lookups in logarithmic time

### Acceptance criteria

- [ ] Unit tests edit a large buffer and look lines up within limits; the size and the limits are written when work starts

### Dependencies

- None

## REQ-EDIT-008: Native menus

| Item | Value |
|------|-------|
| ID | REQ-EDIT-008 |
| Priority | Must |
| Stage | v0.8 |
| Status | Draft |

### Description

- The macOS menu bar (with the standard app menu and Cmd+Q) and context menus, with items bound to handlers and key chords

### Acceptance criteria

- [ ] `examples/editor` has a File and an Edit menu and a context menu

### Dependencies

- REQ-GFX-007

## REQ-EDIT-009: File dialogs and closing windows

| Item | Value |
|------|-------|
| ID | REQ-EDIT-009 |
| Priority | Must |
| Stage | v0.8 |
| Status | Draft |

### Description

- System open and save dialogs
- A close request the application can refuse (unsaved changes), and the edited mark in the window title

### Acceptance criteria

- [ ] `examples/editor` asks before closing with unsaved changes

### Dependencies

- REQ-CORE-013

## REQ-EDIT-010: Color emoji

| Item | Value |
|------|-------|
| ID | REQ-EDIT-010 |
| Priority | Should |
| Stage | v0.8 |
| Status | Draft |

### Description

- Color glyphs (Apple Color Emoji and the like) through an RGBA atlas

### Acceptance criteria

- [ ] Headless render of text with emoji matches a reference image

### Dependencies

- REQ-TEXT-002

## REQ-EDIT-011: Font features

| Item | Value |
|------|-------|
| ID | REQ-EDIT-011 |
| Priority | Should |
| Stage | v0.8 |
| Status | Draft |

### Description

- OpenType features per text (ligatures on and off, tabular numbers) and tab stops

### Acceptance criteria

- [ ] Headless renders with ligatures on and off match reference images

### Dependencies

- REQ-TEXT-003

## REQ-EDIT-012: Shaping cache

| Item | Value |
|------|-------|
| ID | REQ-EDIT-012 |
| Priority | Should |
| Stage | v0.8 |
| Status | Draft |

### Description

- Lines whose text and style did not change keep their shaping from the previous frame

### Acceptance criteria

- [ ] The benchmark of REQ-EDIT-003 shapes only changed lines (counted in a test)

### Dependencies

- REQ-EDIT-003

## REQ-EDIT-013: Bidirectional text

| Item | Value |
|------|-------|
| ID | REQ-EDIT-013 |
| Priority | Should |
| Stage | v0.8 |
| Status | Draft |

### Description

- Right-to-left runs are reordered by the Unicode bidirectional algorithm

### Acceptance criteria

- [ ] Unit test: mixed Hebrew and Latin lines are reordered as the algorithm says

### Dependencies

- REQ-TEXT-003
