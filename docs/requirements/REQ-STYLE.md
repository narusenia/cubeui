# STYLE requirements (Tailwind-like styling, element macros and layout)

## REQ-STYLE-001: Tailwind-like style properties

| Item | Value |
|------|-------|
| ID | REQ-STYLE-001 |
| Priority | Must |
| Stage | v0.1 |
| Status | Draft |

### Description

- Styles are struct literals with named fields (ADR-0004): color, padding and margin, corner radius, border, shadow, size
- Hover and pressed styles nest: `.hover = { ... }`, `.pressed = { ... }`
- `x` and `y` move an element and its children after layout; `clip` cuts the children to the element without scrolling
- A shared style is a constant splatted into a literal: `{ ...BUTTON, .w = 120 }` (ADR-0020)

### Acceptance criteria

- [x] `examples/style` shows every property on macOS, and a snapshot test of the layout result passes

### Dependencies

- REQ-CORE-003

## REQ-STYLE-002: Element tree macros

| Item | Value |
|------|-------|
| ID | REQ-STYLE-002 |
| Priority | Must |
| Stage | v0.1 |
| Status | Draft |

### Description

- Elements are written with trailing-body macro methods on `Cx`, `cx.@div({ ... }) { children };`, so nesting in code matches nesting on screen
- Leaves without children: `cx.box({ ... });`, `cx.text(s, { ... });`, and formatted text `cx.textf("%d", n, style: { ... });`
- They are methods on `Cx` because C3 requires a module prefix (`qbui::@div`) for macros from other modules, but not for methods

### Acceptance criteria

- [x] The element tree of `examples/counter` is written only with these macros, and mistakes such as an unclosed body are compile errors

### Dependencies

- REQ-CORE-003

## REQ-STYLE-003: Flex layout

| Item | Value |
|------|-------|
| ID | REQ-STYLE-003 |
| Priority | Must |
| Stage | v0.1 |
| Status | Draft |

### Description

- Row and column, gap, align, justify, grow, basis, self_align
- `overlay` children take no room along the main axis: the next sibling starts where they do, under them (a text field's caret and selection)
- The layout engine is written in this repository as its own member, `libs/flex/`, and does not import qbui (ADR-0007)

### Acceptance criteria

- [x] Rectangles computed for representative layouts match expected values in unit tests, without a GPU

### Dependencies

- REQ-STYLE-001

## REQ-STYLE-004: Hover styles

| Item | Value |
|------|-------|
| ID | REQ-STYLE-004 |
| Priority | Should |
| Stage | v0.1 |
| Status | Draft |

### Description

- The `hover` style applies while the pointer is over the element, and the `pressed` style while the left button holds it down

### Acceptance criteria

- [x] In `examples/style`, hovering an element changes its color
- [x] Holding the left button on an element shows its pressed colors until the release or the pointer leaves, with or without a click handler (unit test)

### Dependencies

- REQ-STYLE-001
- REQ-INPUT-001

## REQ-STYLE-005: Theme tokens

| Item | Value |
|------|-------|
| ID | REQ-STYLE-005 |
| Priority | Should |
| Stage | v0.1 |
| Status | Draft |

### Description

- Colors, spacing, radii and similar values are named tokens, and styles can refer to tokens
- Replacing the token set changes the look without changing the element tree

### Acceptance criteria

- [x] Replacing the theme changes the colors of the same element tree (unit test)

### Dependencies

- REQ-STYLE-001

## REQ-STYLE-006: Theme switching at run time

| Item | Value |
|------|-------|
| ID | REQ-STYLE-006 |
| Priority | Should |
| Stage | v0.3 |
| Status | Draft |

### Description

- Switch themes while running (light and dark), and follow the OS appearance setting
- Colors transition when the theme changes
- `App.set_theme(theme)` moves the colors over `THEME_TRANSITION`; the App switches between light and dark with the OS appearance until `set_theme` picks a theme (`app.follow_system_theme()` follows it again)

### Acceptance criteria

- [x] Switching the theme changes the colors of the same element tree, and changing the macOS appearance switches it

### Dependencies

- REQ-STYLE-005
- REQ-ANIM-002
