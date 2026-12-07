# ADR-0033: Docking by drag

- Status: Accepted
- Date: 2026-12-08

## Context

The kit's `Split` and `@panel` place panels where the application's code puts them (REQ-EDIT-017). An editor such as qbed lets the user move them: drag a panel's tab onto another group of tabs, or to a side of one to split it, and find the same layout at the next launch (REQ-APP-004). That needs the layout as data the user changes, not as the shape of the render code.

Drag and drop (REQ-INPUT-006) tells a drop target that a value arrived, not where on the target it landed, and a target that is always there takes the presses meant for what is under it.

## Decision

- `kit::Dock` is an entity holding the layout as a tree: a node is a split (row or column, with the first child's share of the room) or a group of tabs (panel ids, the shown one)
- Panels are registered by a stable string id and a title; the application renders a panel's page in the body of `kit::@dock(cx, dock; String id)`, as it renders a split's panes
- Dragging a tab carries a `DockTab` value. While one is dragged, each group shows five drop zones over itself: the middle adds the panel as a tab, an edge splits the group on that side; the part of the group a drop on the zone under the pointer gives the tab (all of it, or the half on that side) is outlined, which the core's `cx.drop_target()` tells the render. A group left without tabs is removed, and its split gives the room to the other child
- The dock is headless first: `kit::headless::@dock` takes a `DockLook` of styles and does the layout, the drags and the zones; `kit::@dock` fills the look from the theme. The tab strips, splitters and zones are laid out in the application's render, and their handlers name the dock's entity with a handle before the method (`cx.on_pointer_down(dock, &Dock.drag, i)`), which every event handler of the core accepts, as click handlers already did
- The core gets `cx.dragging(Type)`, whether a drag carrying a value of that type is moving, and renders the views again when a drag starts and ends, so targets can appear only during a drag
- `Dock.save(allocator)` writes the layout as JSON (splits with their direction and share, groups with their panel ids and the shown one); `Dock.load(text)` reads it back, keeping the registered panels that the text does not place in the first group. Where the text is kept is the application's choice
- A panel can be hidden: it keeps its group, so showing it puts it back where it was, and a group whose panels are all hidden is left out of the layout with its split; the hidden ids are saved with their group. A panel may put a toggle button in a stripe on the left or right side of the dock, as an IDE's tool windows do
- A panel can be a sheet instead, never in a group: it floats over the panes from its stripe's side, taking no room, and pinning fixes it where it floats, as a column beside the panes that takes room; unpinning floats it again. Its toggle button and Escape close it, not a press outside it, since that press would reach the toggle button and open it again
- One panel can be the center, the main area such as an editor's: alone in its group it shows no dock tab, it is never dragged or hidden, and tabs dropped on its group split the group instead of joining it (found when qbed put its editor, with tabs of its own, in a dock)
- Panels detached into windows of their own (REQ-CORE-013) come later; the tree leaves room for them as another kind of node
- Rejected: one drop target per group that guesses the side from the pointer (the drop handler gets no position); zones that are always present (they would take presses); saving through a settings module of qbui's own (none exists, and the application decides where its files go)

## Consequences

- A layout saved by one version of an application can name panels the next version no longer registers; `load` drops them
- Splits inside a dock are proportional; a panel that must keep a fixed size stays in a `Split` outside the dock
