# APP requirements (found by building an application)

qbed, a code editor written with qbui in its own repository, finds what qbui lacks for a real application (ADR-0031). Requirements it finds are added here during v0.8.

## REQ-APP-001: Highlighters with document state

| Item | Value |
|------|-------|
| ID | REQ-APP-001 |
| Priority | Must |
| Stage | v0.8 |
| Status | Draft |

### Description

- An editor's highlighter gets the line number and data of the application's own, so it can color a line from a syntax tree of the whole text, such as one kept by tree-sitter
- The highlighter learns which lines changed after an edit, so it can update its state before the visible lines are drawn
- Constructs over several lines, such as block comments, are colored without the highlighter scanning the text from the start

### Acceptance criteria

- [ ] `examples/editor` colors a block comment over several lines, and an edit that opens or closes it recolors the lines below
- [ ] Unit test: after an edit the highlighter is told the first and last changed lines

### Dependencies

- REQ-EDIT-001, REQ-EDIT-006

## REQ-APP-002: Bundled icon set

| Item | Value |
|------|-------|
| ID | REQ-APP-002 |
| Priority | Should |
| Stage | v0.8 |
| Status | Draft |

### Description

- Icons from Lucide (ISC license) shipped with qbui, chosen for applications such as file trees, tabs and command palettes, named by an enum like `IconName`
- Drawn at any size in the color of the text around them
- The license text ships with the icons

### Acceptance criteria

- [ ] `examples/components` shows every bundled icon at two sizes, in light and dark themes
- [ ] Unit test: every name in the enum has an icon that parses

### Dependencies

- REQ-GFX-011

## REQ-APP-003: Child processes, pipes and file watching

| Item | Value |
|------|-------|
| ID | REQ-APP-003 |
| Priority | Should |
| Stage | v0.8 |
| Status | Draft |

### Description

- Start a child process with arguments, write to its standard input, read its standard output and standard error, and learn when it exits
- Watch a folder tree for created, changed, removed and renamed files
- A workspace member that does not import qbui, like `rope/`; an application runs it on worker threads and hands its results to entities as messages (ADR-0013)
- On macOS, Linux and Windows
- Coroutines and an await equivalent stay for later (REQ-FUT-009)

### Acceptance criteria

- [ ] Unit test: a child process echoes what is written to it, and its exit code is read
- [ ] Unit test: a file created, changed and removed in a watched folder is reported
- [ ] An example runs a command and shows its output in a window while the window keeps answering

### Dependencies

- REQ-CORE-008

## REQ-APP-004: Docking by drag

| Item | Value |
|------|-------|
| ID | REQ-APP-004 |
| Priority | Should |
| Stage | v0.8 |
| Status | Draft |

### Description

- Tabs of docked panels (REQ-EDIT-017) dragged to other places or new splits, with the drop target shown, and the layout saved and restored
- Panels detached into windows of their own (REQ-CORE-013)

### Acceptance criteria

- [ ] `examples/editor` moves a panel's tab to another dock and into a new split by dragging, and restores the layout at the next launch
- [ ] Unit test: a saved layout read back gives the same docks, splits and tabs

### Dependencies

- REQ-EDIT-017, REQ-INPUT-006
