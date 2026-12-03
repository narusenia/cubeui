# ADR-0004: Struct literal styles and trailing-body element macros

- Status: Accepted
- Date: 2026-12-04

## Context

Styles should be written like Tailwind, using C3 macros where they help.

## Decision

- Styles are struct literals with named fields: `{ .p = 4, .bg = theme::SURFACE, .rounded = LG }`
- Hover styles nest: `.hover = { .bg = ... }`
- Elements are trailing-body macro methods on `Cx`: `cx.@div({ ... }) { children };`, so nesting in code matches nesting on screen
- Rejected: free macros such as `@div(cx, ...)`; C3 requires them to be written `cubeui::@div` outside the cubeui module
- Rejected: method chains (`style().p(4).bg(...)`, more to write and more temporaries)
- Rejected for now: Tailwind class strings (`"p-4 bg-surface"`); typos would only show at run time unless C3 macros can check the string at compile time. Whether to add it later is TBD

## Consequences

- Type checking and editor completion work on styles
- A little longer than Tailwind class strings
