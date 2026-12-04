# ADR-0014: Nested views mounted by handle

- Status: Accepted
- Date: 2026-12-04

## Context

Only the root view's element tree reached the window, so an application was one entity or a root that drew everything itself. Larger screens need parts that keep their own state and render on their own (a list, a counter, a sidebar). Each view already has its own element arena that is reset only when it renders again (ADR-0003), so a child's tree can outlive its parent's render and the other way round.

## Decision

- A parent places a child view in its render with `cx.view(handle)`; the child is an entity the parent created and keeps a handle to, and releases itself
- The child's root element takes the place of the mount: it is laid out, drawn and hit-tested as a child of the parent element, with no box in between
- The parent and the child render independently: a notify renders only that view, and a parent's render reuses the child's last tree
- Before each layout, the App links every mount to the current tree of its child, because a child that rendered again has a new tree in its arena
- A child that was released draws nothing; a child mounted a second time, or inside its own tree, is drawn only at its first mount, with one warning
- Rejected: children created during render and kept by position, as in React (needs stable identities and a collector for children that disappear)
- Rejected: a styled box around each child (one more level; the child's own `grow` and alignment would not reach the parent)

## Consequences

- Pointer events on a child's elements dirty the child, not the parent, because elements remember the entity that made them
- Text styles inherit across the mount, as they do between elements
- Linking walks the window's tree once per frame that is drawn
- Key events still go to the root view until focus exists (v0.2)
