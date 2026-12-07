# ADR-0032: Style method chains

- Status: Accepted
- Date: 2026-12-08

## Context

A style is a struct literal with named fields: `{ .flex = COLUMN, .grow = 1, .p = 16, .bg = qbui::rgb(0x1a1a1a) }`. It reads well, but a language server has to know the literal's type to complete `.fl`, and inside a macro's named argument (`style: { ... }`) the C3 language server used with qbed does not, so nothing is completed. A chain of methods (`.col().grow(1).p(16)`) is completed from the type of the value before the dot, as gpui's builders are.

C3 does not let a method share a name with a field of its type, so `Style` itself cannot have a method `grow`. A struct holding the style as an `inline` member can: its methods do not clash with the inner fields, and it converts to `Style` wherever one is taken, so every `style` parameter accepts it unchanged.

## Decision

- `qbui::sx()` starts a chain: an `Sx`, a struct with one `inline Style style` member
- `Sx` has one method per `Style` field, named as the field and taking its value: `.grow(1)`, `.p(16)`, `.bg(color)`, `.hover({ .bg = color })`; a bool field's method takes `bool on = true`, so `.nowrap()` sets it
- A few short methods set common pairs: `.row()` and `.col()` (the flex direction), `.center()` (align and justify)
- Each method returns the changed `Sx` by value, so a chain is one expression; a constant style stays a struct literal, since a chain is a call
- The struct literal stays the main form; the two mix where a style is taken, since `Sx` converts to `Style`
- A test checks that every `Style` field has its method, so a new field cannot be forgotten
- Rejected: methods on `Style` (C3 forbids a method named as a field); an inline typedef of `Style` (its methods hide the fields they set); a second set of names such as `with_grow` (longer, and not what the field is called)

## Consequences

- Adding a `Style` field means adding its `Sx` method, or the test fails
- A chain copies the style once per method; styles are built during render, where that is small
