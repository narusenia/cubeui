# ADR-0045: Lengths stay plain floats, other units are tagged inside them

- Status: Accepted
- Date: 2026-12-10

## Context

A style is a struct literal, and C3 fills every field left out with zero, with no default of its own (ADR-0020). So 0 is the only value that can mean "not set": a `w`, `h` or `basis` of 0 sizes from the content. That left no way to write an element of width 0, or a basis of 0 for children that share a row equally whatever their content (CSS `flex: 1`). Units other than logical pixels, such as a multiple of the font size or a share of the parent, may be wanted later.

## Decision

- Lengths stay `float` in logical pixels: `.w = 40`, `.p = t.space * 2`.
- An explicit 0 is `qbui::ZERO`, negative zero, which compares equal to 0 but differs in its sign bit; `flex::is_set` tells it from 0 for `width`, `height` and `basis`.
- Units added later, such as `em(1.5)` or `pct(50)`, are tagged inside the float as NaN payloads that `Style.layout` and the flex engine turn into pixels, so plain numbers keep working and nothing written today changes.
- Rejected: a length type with a function for every unit (`.w = px(40)`). C3 does not turn a number into a struct, so every length in every style, and every sum of theme tokens, would be wrapped, and every place that reads a length back would convert it. A flag per field (`zero_w`) was rejected as clutter.

## Consequences

- A computed size that comes out as -0.0 counts as an explicit 0.
- Code that does arithmetic on style lengths must not meet a tagged unit once units come; until then every length is a plain number.
