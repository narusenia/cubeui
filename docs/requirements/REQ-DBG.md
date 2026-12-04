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

- List entities and show their state

### Acceptance criteria

- [ ] `examples/counter` shows the entity list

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

- Log which entity received which message

### Acceptance criteria

- [ ] `examples/counter` shows the message log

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

- Clicking an element tells which source line created it; the element macros record `$$FILE` and `$$LINE`

### Acceptance criteria

- [ ] `$$FILE` and `$$LINE` recorded by the macros appear in the dump

### Dependencies

- REQ-STYLE-002

## REQ-DBG-007: In-app inspector

| Item | Value |
|------|-------|
| ID | REQ-DBG-007 |
| Priority | Could |
| Stage | v0.4 |
| Status | Draft |

### Description

- A separate window or panel that shows REQ-DBG-004 to REQ-DBG-006

### Acceptance criteria

- [ ] The inspector shows the information of REQ-DBG-004 to REQ-DBG-006

### Dependencies

- REQ-DBG-004
- REQ-DBG-005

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
