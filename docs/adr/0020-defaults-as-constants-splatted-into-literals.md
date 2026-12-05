# ADR-0020: Defaults are constants splatted into struct literals

- Status: Accepted
- Date: 2026-12-05

## Context

Styles and options are struct literals (ADR-0004). C3 has no default values for struct fields, no static methods and no type-scoped constants, so there is no `Default` trait as in Rust. Omitted fields are zero, so cubeui gives every field a zero value that means "not set" (`fade` instead of opacity, a zero size taken from content). Some values still want a named starting point: a transition's duration and easing, a button style shared by several buttons with small differences. C3 can splat a value into a named initializer: `{ ...BASE, .w = 50 }` starts from `BASE` and sets `w`, a given 0 included.

## Decision

- A named starting point is a constant of the struct type, and callers splat it: `.transition = transition::QUICK`, `{ ...transition::SMOOTH, .layout = true }`, `{ ...TILE, .bg = GREEN }`
- Fields keep "zero means not set", so a literal without a splat stays valid
- Rejected: a `Style.with(over)` method that copies the non-zero fields of `over` (it cannot set a field back to 0, and it duplicates a language feature)
- Rejected: a generic `@defaults(Type)`, like Rust's `Default::default()` (zero already is the default of every cubeui type; a macro method returning the defaults is not constant, so it cannot start a `const`; a library macro cannot find the caller's `TYPE_DEFAULTS` constant by name)
- Rejected: an `opacity` field defaulting to 1 (a literal without a splat would be invisible)

## Consequences

- No builder functions or per-type default functions in the API; presets are plain constants that can be read, printed and combined
- `fade` stays inverted (0 = opaque); `Spring` stiffness and damping of 0 still take their defaults
