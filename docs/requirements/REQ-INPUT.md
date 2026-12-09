# INPUT requirements (Pointer, keyboard, scrolling, focus and shortcuts)

## REQ-INPUT-001: Pointer hit testing

| Item | Value |
|------|-------|
| ID | REQ-INPUT-001 |
| Priority | Must |
| Stage | v0.1 |
| Status | Draft |

### Description

- Hover, press and click are delivered to the topmost element under the pointer
- An element with pointer handlers gets presses on it as `PointerEvent`s, in its own coordinates, and then the moves and the release until the button goes up, so it can follow drags (v0.4, REQ-INPUT-007; before: an entity `pointer` method)

### Acceptance criteria

- [x] With overlapping elements only the topmost receives the click (unit test, no GPU)

### Dependencies

- REQ-STYLE-003

## REQ-INPUT-002: Scrolling

| Item | Value |
|------|-------|
| ID | REQ-INPUT-002 |
| Priority | Must |
| Stage | v0.1 |
| Status | Draft |

### Description

- Mouse wheel and trackpad scrolling; scroll regions clip their content
- Thumbs can be dragged, and a press on a track beside its thumb scrolls a page toward the press
- A region's thumbs can be hidden, or shown only while it scrolls or the pointer is over it and faded out at rest
- Keys that no key handler takes (or that the last one passes on) scroll the region under the pointer, else the first one: arrows, Page Up / Page Down, Space and Shift+Space, Home and End

### Acceptance criteria

- [x] In `examples/scroll` a long list scrolls and content outside the region is clipped
- [x] Unit test: hidden thumbs draw nothing and have no track; auto-hiding thumbs show while scrolling or hovered and fade out at rest

### Dependencies

- REQ-INPUT-001

## REQ-INPUT-003: Keyboard input and focus

| Item | Value |
|------|-------|
| ID | REQ-INPUT-003 |
| Priority | Must |
| Stage | v0.1 (key events), v0.2 (focus) |
| Status | Draft |

### Description

- v0.1: key events reach entities as messages
- v0.4: an element holds the focus, and keys start at it (REQ-INPUT-007, ADR-0021)
- v0.2: an entity holds the focus and receives the key events (`cx.focus(handle)`, `cx.blur()`, `cx.has_focus()`). Pressing an element with `.focusable` gives the focus to the entity that rendered it; pressing elsewhere takes it away. Without a focused entity that has a `key` method, the window's root view gets the key events. The entities that gain and lose the focus render again

### Acceptance criteria

- [x] A key press delivers a message to the focused entity (unit test)

### Dependencies

- REQ-CORE-004

## REQ-INPUT-004: Focus navigation

| Item | Value |
|------|-------|
| ID | REQ-INPUT-004 |
| Priority | Should |
| Stage | v0.2 |
| Status | Draft |

### Description

- Tab moves focus to the next focusable element in tree order, Shift+Tab to the previous one, wrapping around; the Tab key events then reach no entity. Without focusable elements Tab is an ordinary key

### Acceptance criteria

- [x] Tab moves focus to the next element

### Dependencies

- REQ-INPUT-003

## REQ-INPUT-005: Shortcuts

| Item | Value |
|------|-------|
| ID | REQ-INPUT-005 |
| Priority | Should |
| Stage | v0.2 |
| Status | Draft |

### Description

- A key binding table maps keys to actions: `Keymap{Action}` binds chords written as text ("primary+shift+z"; `primary` is Cmd on macOS and Ctrl elsewhere) to values of the app's or a widget's action type, and an `on_key_down` handler looks the event up (an entity's `key` method before v0.4). A later binding of the same chord wins, so apps bind over a widget's defaults; bindings can be removed by chord, by chord and action, or all at once, so an app can rebuild a keymap from user settings

### Acceptance criteria

- [x] Actions are looked up from the key binding table (unit test)

### Dependencies

- REQ-INPUT-003

## REQ-INPUT-006: Drag and drop

| Item | Value |
|------|-------|
| ID | REQ-INPUT-006 |
| Priority | Should |
| Stage | v0.4 |
| Status | Draft |

### Description

- `cx.drag(value)` among an element's arguments makes it draggable, carrying a copy of `value`; while it is dragged, a copy of the element follows the pointer (ADR-0022)
- `cx.on_drop(&T.m[, arg])` accepts drops whose value has the type of the method's last parameter; targets that accept the dragged value show `Style.drop_over` colors
- Files dragged in from the system (Finder) drop as `Paths` on targets whose method takes `Paths`

### Acceptance criteria

- [x] In `examples/dnd` a card can be dragged to another column, and a file from Finder dropped on the window lists its path
- [x] A drop reaches only targets whose method takes the dragged value's type (unit test)

### Dependencies

- REQ-INPUT-001

## REQ-INPUT-007: Element handlers for every kind of input

| Item | Value |
|------|-------|
| ID | REQ-INPUT-007 |
| Priority | Should |
| Stage | v0.4 |
| Status | Draft |

### Description

- Handlers are arguments of the element macro after its style, not statements in its body: `cx.@div(ROW, cx.on_click(&List.select, i)) { ... };`, `cx.text("Open", LINK, cx.on_click(&Doc.open))` (ADR-0021)
- Handlers without an event keep the three forms of `on_click` (a method of the rendering entity, a message to it, a message to a handle): `on_click`, `on_right_click`, `on_double_click`, `on_enter`, `on_leave`, `on_focus`, `on_blur`, and `on_key(chord, ...)` for one key chord in the keymap's notation
- Handlers with an event take only a method, which gets the event as its last parameter: `on_hover` (`bool over`), `on_key_down`, `on_key_up` (`KeyEvent`), `on_text` (`TextEvent`), `on_pointer_down`, `on_pointer_move`, `on_pointer_up` (`PointerEvent`, from the element's top-left corner), `on_scroll`
- The focus belongs to an element. Keys and text go to the focused element and then to its ancestors, across views, until a handler takes them; a handler takes its event unless it calls `cx.propagate()`
- When the focused element is not found again after a render, because the elements above it changed (a dock panel hidden, a split turned), its entity keeps the focus on its first focusable element
- The element that gets a pointer press gets the moves and the release until the button goes up. Wheel events go from the innermost element outwards to the first `on_scroll`, then to built-in scrolling
- The `key`, `pointer` and `text` methods of entities are removed; `TextField` uses element handlers

### Acceptance criteria

- [x] Each handler runs for its input on the element it is attached to, in each form it takes (unit tests)
- [x] A key goes to the focused element, then to its ancestors, and stops at the first handler that does not call `cx.propagate()` (unit test)
- [x] Two focusable elements of one entity take the focus in turn with Tab (unit test)
- [x] A focused text field in a dock keeps the focus when a sibling panel hides and shows (`libs/kit/test/dock_test.c3`)
- [x] The examples and `TextField` handle input with element handlers only

### Dependencies

- REQ-INPUT-001
- REQ-INPUT-003
- REQ-CORE-004

## REQ-INPUT-008: Relative pointer motion while dragging

| Item | Value |
|------|-------|
| ID | REQ-INPUT-008 |
| Priority | Should |
| Stage | v0.9 |
| Status | Draft |

### Description

- A drag can ask to hide the pointer and get its motion as deltas, so it goes on past the edge of the screen, as scrubbers and knobs do in media apps (REQ-KIT-003)
- When the drag ends the pointer shows again where the drag started
- On macOS, Linux (X11) and Windows

### Acceptance criteria

- [x] Unit test with the stub backend: a drag in relative mode gets deltas and the pointer is hidden, then shown at its start when the drag ends
- [ ] Checked by hand on each OS: a scrubber dragged past the edge of the screen keeps changing its value

### Dependencies

- REQ-INPUT-007
- REQ-GFX-007
- REQ-GFX-008
- REQ-GFX-009
