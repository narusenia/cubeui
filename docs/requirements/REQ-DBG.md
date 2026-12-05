# DBG requirements (Debugging and inspection)

## REQ-DBG-001: Layout overlay

| Item | Value |
|------|-------|
| ID | REQ-DBG-001 |
| Priority | Must |
| Stage | v0.1 |
| Status | Draft |

### Description

- One shortcut (Cmd+Option+I) toggles an overlay of layout rectangles

### Acceptance criteria

- [x] In `examples/style` pressing the key draws the rectangles over the UI

### Dependencies

- REQ-STYLE-003

## REQ-DBG-002: Element tree dump

| Item | Value |
|------|-------|
| ID | REQ-DBG-002 |
| Priority | Must |
| Stage | v0.1 |
| Status | Draft |

### Description

- Dump the element tree as text, with the style and rectangle of each element

### Acceptance criteria

- [x] The dump matches a snapshot test

### Dependencies

- REQ-CORE-003

## REQ-DBG-003: Frame statistics

| Item | Value |
|------|-------|
| ID | REQ-DBG-003 |
| Priority | Must |
| Stage | v0.1 |
| Status | Draft |

### Description

- Frame count, render calls, drawn primitives, time per frame

### Acceptance criteria

- [x] The values used by the REQ-CORE-005 check can be read (unit test)

### Dependencies

- REQ-CORE-005

## REQ-DBG-004: Entity list and state

| Item | Value |
|------|-------|
| ID | REQ-DBG-004 |
| Priority | Should |
| Stage | v0.4 |
| Status | Draft |

### Description

- List the live entities with their type, and show the fields of the selected one

### Acceptance criteria

- [ ] The inspector lists the entities of `examples/counter` and shows the count of the counter

### Dependencies

- REQ-CORE-002

## REQ-DBG-005: Message log

| Item | Value |
|------|-------|
| ID | REQ-DBG-005 |
| Priority | Should |
| Stage | v0.4 |
| Status | Draft |

### Description

- Log which entity received which message or method handler, newest first, with the message's value

### Acceptance criteria

- [ ] The inspector shows the messages `examples/counter` receives as its buttons are clicked

### Dependencies

- REQ-CORE-004

## REQ-DBG-006: Source location of elements

| Item | Value |
|------|-------|
| ID | REQ-DBG-006 |
| Priority | Should |
| Stage | v0.4 |
| Status | Draft |

### Description

- Picking an element in the inspector tells which source line created it; the element macros record `$$FILE` and `$$LINE`

### Acceptance criteria

- [x] `$$FILE` and `$$LINE` recorded by the macros appear in the dump
- [ ] Clicking an element while picking shows its source line and style in the inspector

### Dependencies

- REQ-STYLE-002

## REQ-DBG-007: In-app inspector

| Item | Value |
|------|-------|
| ID | REQ-DBG-007 |
| Priority | Should |
| Stage | v0.4 |
| Status | Draft |

### Description

- A window of its own (REQ-CORE-013), opened and closed with a key in debug builds, that shows REQ-DBG-004 to REQ-DBG-006 in tabs (ADR-0024)
- Written with cubeui itself; left out of release builds (REQ-DBG-008)

### Acceptance criteria

- [ ] The inspector shows the information of REQ-DBG-004 to REQ-DBG-006 for `examples/counter`

### Dependencies

- REQ-DBG-004
- REQ-DBG-005
- REQ-DBG-006
- REQ-CORE-013

## REQ-DBG-008: Debug features left out of release builds

| Item | Value |
|------|-------|
| ID | REQ-DBG-008 |
| Priority | Must |
| Stage | v0.1 |
| Status | Draft |

### Description

- Debug features are compiled out of release builds

### Acceptance criteria

- [x] The release binary contains no debug symbols of these features (checked with `nm` or similar: `mise run check:release`)

### Dependencies

- None
