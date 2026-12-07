# ADR-0036: Documents in a dock, apart from tool panels

- Status: Accepted
- Date: 2026-12-08

## Context

`kit::Dock` (ADR-0033) holds panels the application registers once, with strings it keeps: tool panels such as a file tree or an output. An editor such as qbed also has documents, one tab per open file, which come and go while it runs, change their titles, show whether they have unsaved changes and ask before they close. qbed drew them with `kit::@tab_strip` inside the dock's center panel, so a file's tab could not be dragged to split the editor area or into another group.

Zed keeps the two apart: tool panels live in docks on the sides, and documents in panes of a center pane group that splits; a document never goes into a dock, and a panel never into a pane. When the last item of a pane closes, the pane goes, except the last one, which stays empty.

## Decision

- A dock's panel is a tool panel (`add`) or a document (`open`); the dock copies a document's id, title and detail and frees them when it closes, since files are renamed while open
- Documents are only in editor groups: the group of the center panel and the groups that hold documents. A document's tab can be dropped in the middle of an editor group or on a side of one, which splits it; while a document is dragged, only editor groups show drop zones. Tool panels split editor groups but do not join them, as with the center panel before. The two drags carry different values (`DockTab`, `DockDocument`), so a group knows which zones to show
- The center panel is the editor area's empty view: it has no tab in a group with documents, and shows when the last one closes. When its group has no documents left and another group has, it moves there and its group goes, so closing or dragging away the last document of a group closes the group, and only the last editor group stays empty
- A document's tab is drawn as `kit::@tab_strip` draws one: icon, modified dot, title, detail and close button, focusable with Left and Right, the strip scrolling sideways. The close button and a middle click send `on_close` with `closing` set, for the app to ask about unsaved changes and call `remove`; without `on_close` the document closes at once
- `open` puts a document in the group of the active document (the one shown last), else the center panel's, as Zed opens into the active pane; an id already open is shown instead
- Indices stay valid: a closed document leaves a free slot that the next `open` takes, so the indices of the others do not move
- `save` writes documents by id in their groups like other panels. Documents are the app's to reopen: it opens them before `load`, which puts them back in their groups and splits; ids not open are dropped with their groups, and documents the text does not place go to the center panel's group
- Rejected: a separate document tree beside the dock's (two drag systems and two saved layouts for one area); letting documents and tool panels mix in groups (an editor's tool panels would end up among files, and closing files would leave tool groups behind); removing panels by index shifting the list (stale indices in handlers and in the app)

## Consequences

- An app that names documents by path saves layouts that name files; a file gone by the next launch drops out of the layout
- Tool panels cannot be closed or added at run time yet; they are hidden instead
