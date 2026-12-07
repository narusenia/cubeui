# ADR-0025: Icon sets are enums of SVG text

- Status: Accepted
- Date: 2026-12-05

## Context

ADR-0010 bundled no icons. Loading icons one by one into variables leaves each application to keep a table of them, and qbui's own parts (check boxes, close buttons, disclosure chevrons) need a few icons of their own.

## Decision

- `app.load_icon(path)` and `app.icon(svg)` load one icon
- An enum whose values hold SVG text, filled with `$embed`, names a set of icons: `cx.icon(AppIcon.CHECK, style)`. Each icon is parsed on first use and kept
- qbui ships `qbui::IconName` with the few icons it uses itself (check, close, chevrons and similar); a full icon set stays out (REQ-FUT-007)
- Rejected: icons only loaded one by one (every application keeps its own table)
- Rejected: bundle a full icon set (size and licence notes for what most applications do not use)

## Consequences

- Libraries can ship icon sets as enums in the same way
- The icons in `IconName` need a licence that allows bundling, noted next to them
- Later (ADR-0031, REQ-APP-002): a chosen part of Lucide ships as the enum `qbui::Lucide`, its licence text in the same file; `IconName` stays for qbui's own parts
