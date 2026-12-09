---
paths:
  - "**/*.c3"
  - "**/*.c3i"
---

# qbui coding style

The C3 language rules are in `c3.md`. This file covers what the formatter does not decide.

## Formatting

- `mise run fmt` formats every member; `mise run test` fails when a file is not formatted. The settings are in `c3ro.json` (`"fmt"`): K&R braces (`if (x) {`, `} else {`, `fn void f() {`), 120 columns, tabs, no alignment of `=`.
- Format before committing. Do not hand-align code or trailing comments; the formatter undoes it.
- Commit a formatting-only change separately from a change in behavior.
- Generated files (`libs/backend/*/src/shaders/*.c3`, `examples/*/src/shaders/*.c3`) are written by `mise run shaders` from `tools/shaders/` and `examples/*/shaders/`, not edited.
- c3fmt 0.3.4 does not know `excuse` and indents it; wrap the declaration and its doc comment in `// c3fmt off` / `// c3fmt on`.

## Blank lines

- One blank line between top-level declarations.
- Inside a function, one blank line between steps that do different things (set up, the work, clean up), none inside a step.
- A function that needs more than three such steps, or about 40 lines, is split into named functions.

## Comments

- In English. Write why, a limit or a unit; do not repeat what the code says.
- Every public `fn`, `macro`, `struct`, `enum`, `const`, `alias` and `excuse` outside tests gets a `<* *>` doc comment: one sentence on what it does or holds, then preconditions, ownership of returned memory and units when they matter. Contracts (`@require`, `@param`) go in the same comment.
- Exceptions: tests, examples, `@private` declarations, and C bindings (declarations that mirror a C header, such as `x11.c3` and `hb.c3`). A binding module says once at the top which header it mirrors; a binding gets its own comment only where it differs from the header.
- Trailing comments are for short notes on a field or a line (`// physical pixels`). If the formatter would wrap the line because of the comment, move the comment to the line above.
- A known limit is written `// shortcut: <the limit>, <when to upgrade>`.
- No ADR numbers or task IDs outside `docs/`.
- No commented-out code; delete it (git keeps it).

## Logging

- Log through the member's `logging` module (`text::logging`, `qbui_macos::logging`), not `io::eprintfn`; it adds the member's prefix and category.
- ERROR: a call failed and the caller gets a fault. WARN: something is wrong but the app goes on (a skipped frame, a full atlas); warn once, not every frame. INFO: lifecycle (window opened, font loaded). DEBUG: things that change while running (resizes, buffers growing). Nothing per frame above VERBOSE.
- Say what happened and with which values, in lowercase without a final period: `"cannot read font %s: %s"`.

## Names

- Beyond what the compiler enforces: whole words, except common short names (`x`, `y`, `w`, `h`, `i`, `n`, `e` for an element, `rect`, `msg`), the CSS-like shorthands of `Style` (`bg`, `p`, `px`, `mx`) and the steps of a theme `Scale` (`sm`, `md`, `lg`), which styles write many times in a line.
- Booleans read as a fact: `loaded`, `dirty`, `has_text`.
- Tests are named as the behavior they check: `narrower_boxes_wrap_into_more_lines`.
- A public type or function of `libs/kit/` never reuses the name of one in the core (`qbui`): apps import both, and the core's name wins or the build fails, as `Timeline`, `Clip` and `Inspector` did. Name the kit's after what it shows (`TimelineView`, `TimelineClip`, `PropertyInspector`)
