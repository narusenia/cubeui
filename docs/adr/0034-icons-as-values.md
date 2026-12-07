# ADR-0034: Icons as values

- Status: Accepted
- Date: 2026-12-08

## Context

An icon comes in three forms: a value of `IconName` (the few icons qbui draws itself), a value of an icon enum such as `Lucide` or an application's own (an enum whose values hold SVG text in a field named `svg`), or an `Icon` read at run time with `app.icon(svg)`. `cx.icon` is a macro and takes any of them.

The kit now gives icons to buttons, tabs, tree rows, palette items, completions, list items and menus. Their item structs (`TabItem`, `PaletteItem`, ...) need a field of one type that holds any of the three, written in a struct literal while rendering, where the App is at hand but registering an icon there would be noise.

## Decision

- `Icon` holds either a loaded icon (`id`) or SVG text (`svg`) read the first time it is drawn and kept until the App is freed, keyed by the text's address; enum values given to `cx.icon` go through the same cache
- `qbui::icon(value)` makes an `Icon` from a value of any icon enum, and returns an `Icon` as it is: `.icon = qbui::icon(Lucide.FILE)`
- Components and items take `Icon`; the zero `Icon` is no icon, and draws nothing
- `cx.icon` keeps taking enum values directly
- Rejected: a field of each enum type (an item could not take another set's icons); a typeid and ordinal pair (it needs the SVG text anyway to read the icon); registering icons into the App before rendering (every item would need the App, and ids would have to be kept)

## Consequences

- An `Icon` made from SVG text needs the text to outlive the App, as enum constants and `$embed`ded files do; text read at run time goes through `app.icon(svg)` instead
