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
- An entity with a `pointer` method gets presses on its elements as `PointerEvent`s, in its own coordinates, and then the moves and the release until the button goes up, so it can follow drags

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
- Keys that no entity takes (no focused entity and no root view with a `key` method) scroll the region under the pointer, else the first one: arrows, Page Up / Page Down, Space and Shift+Space, Home and End

### Acceptance criteria

- [x] In `examples/scroll` a long list scrolls and content outside the region is clipped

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

- A key binding table maps keys to actions: `Keymap{Action}` binds chords written as text ("primary+shift+z"; `primary` is Cmd on macOS and Ctrl elsewhere) to values of the app's or a widget's action type, and an entity's `key` method looks the event up. A later binding of the same chord wins, so apps bind over a widget's defaults

### Acceptance criteria

- [x] Actions are looked up from the key binding table (unit test)

### Dependencies

- REQ-INPUT-003

## REQ-INPUT-006: Drag and drop

| Item | Value |
|------|-------|
| ID | REQ-INPUT-006 |
| Priority | Could |
| Stage | v0.4 |
| Status | Draft |

### Description

- Drag an element and drop it on another element

### Acceptance criteria

- [ ] In `examples/dnd` an element can be dropped on another element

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

- Every kind of input can be handled on an element with an `on_*` handler, in the same three forms as `on_click` (a method of the rendering entity, a message to it, a message to a handle), so an entity needs no `key` or `pointer` method for ordinary cases
- Candidates, to be settled in a design decision when the work starts: keys while the element's entity has the focus (`on_key_pressed`, `on_key_released`, or per chord), hovering (`on_hover` with whether the pointer is over the element), focus (`on_focus`, `on_blur`), raw pointer events (`on_pointer_down`, `on_pointer_move`, `on_pointer_up`), wheel scrolling (`on_scroll`), and drags (with REQ-INPUT-006)
- Handlers that need the event (the key, the pointer position) get it as their argument

### Acceptance criteria

- [ ] Each handler runs for its input on the element it is attached to, in each of the three forms (unit tests)
- [ ] An example handles keys and hovering with element handlers only

### Dependencies

- REQ-INPUT-001
- REQ-INPUT-003
- REQ-CORE-004
