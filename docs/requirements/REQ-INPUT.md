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
- v0.2: an element can hold focus and receives the key events

### Acceptance criteria

- [ ] A key press delivers a message to the focused entity (unit test)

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

- Tab moves focus to the next focusable element

### Acceptance criteria

- [ ] Tab moves focus to the next element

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

- A key binding table maps keys to actions

### Acceptance criteria

- [ ] Actions are looked up from the key binding table (unit test)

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
