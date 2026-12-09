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

- [x] `examples/editor` colors a block comment over several lines, and an edit that opens or closes it recolors the lines below
- [x] Unit test: after an edit the highlighter is told the first and last changed lines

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

- Icons from Lucide (ISC license) shipped with qbui, chosen for applications such as file trees, tabs and command palettes, named by the enum `Lucide` (`cx.icon(Lucide.FOLDER)`), in the member `libs/lucide/` (module `qbui::lucide`, reached by `import qbui;`), which has no dependencies
- Drawn at any size in the color of the text around them
- The license text ships with the icons

### Acceptance criteria

- [x] `examples/components` shows every bundled icon at two sizes, in light and dark themes
- [x] Unit test: every name in the enum has an icon that parses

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
- Watch a file or a folder tree for created, changed, removed and renamed files: `handle.watch_path(cx, path, &T.method)` runs the entity's method with a `FileChange` per change, once changes have settled for a debounce, and `cx.unwatch` stops it; a watched file replaced by a rename, as editors save, is reported modified (ADR-0041)
- Child processes: `handle.run_process(cx, command, &T.method)` starts a program with its arguments, folder and added environment variables, and runs the entity's method with a `ProcessOutput` for each line of its standard output and error and for its exit; `cx.write_process`, `cx.close_process_input` and `cx.end_process` (with a grace) drive it, and it is killed when the entity is released (ADR-0043)
- On macOS, Linux and Windows
- Coroutines and an await equivalent stay for later (REQ-FUT-009)

### Acceptance criteria

- [ ] Unit test: a child process echoes what is written to it, and its exit code is read
- [x] Unit test: a file created, changed and removed in a watched folder is reported
- [x] Unit test: a rename, a watched file replaced by a rename, and a change in a folder below a recursive watch are reported; `unwatch_path` stops the changes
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
- Documents, such as open files, opened, renamed and closed at run time as tabs of the dock, with a close button the app answers, dragged to split the editor area, apart from tool panels
- The app is told when the user makes another document active, so it needs no copy of the dock's state (ADR-0042)

### Acceptance criteria

- [ ] `examples/editor` moves a panel's tab to another dock and into a new split by dragging, and restores the layout at the next launch
- [x] Unit test: a saved layout read back gives the same docks, splits and tabs
- [x] Unit test: documents open, close by their close button or a middle click through the app, split the editor area by dragging and join it again, and closing the last one keeps the editor area
- [x] Unit test: clicking another document's tab sends the dock's `on_change`, and opening a document from code does not

### Dependencies

- REQ-EDIT-017, REQ-INPUT-006

## REQ-APP-005: Inspector as readable as a browser's

| Item | Value |
|------|-------|
| ID | REQ-APP-005 |
| Priority | Should |
| Stage | v0.8 |
| Status | Draft |

### Description

- The in-app inspector (REQ-DBG-007), made readable enough to debug an application the size of qbed
- Two panes: a list or tree on the left, the details of the selected item on the right, with a splitter between them
- The element tree of a window, with rows that fold and open; the element under the pointer in a row is outlined in the application's window, and an element picked in the window opens and selects its row
- For the selected element: the style properties that differ from the defaults, the box model (margin, border, padding and size, as laid out), and the source line that made it (REQ-DBG-006)
- Entities, messages and elements filtered by a text typed in a search field
- Still written with the core alone (the core cannot use the kit) and left out of release builds (REQ-DBG-008)

### Acceptance criteria

- [ ] In `examples/editor`, the inspector shows the element tree of the main window; folding a row hides its children, and hovering a row outlines the element in the main window
- [ ] Picking an element in the main window selects its row and shows its style, box model and source line
- [ ] Typing in the search field narrows each tab to the matching rows
- [x] Unit test: the style shown for an element lists only properties that differ from the defaults

### Dependencies

- REQ-DBG-004 to 007

## REQ-APP-006: Language server client

| Item | Value |
|------|-------|
| ID | REQ-APP-006 |
| Priority | Should |
| Stage | v0.8 |
| Status | Draft |

### Description

- A client of the Language Server Protocol in the kit (`qbui::kit::lsp`), moved from qbed (ADR-0038): it starts a language server as a child process of an entity, in a folder and with added environment variables, talks to it over standard input and output, and gives diagnostics, completions, definitions, references, renames, code actions, signature help, hover text and the server's standard error as events
- The server's output arrives as the entity's messages (ADR-0043); decoding and requests run on the UI thread, and stopping the client does not wait for the server
- JSON-RPC framing with `Content-Length` headers (`qbui::kit::jsonrpc`), read in pieces as they arrive and refusing broken headers and oversized messages
- Positions in UTF-16 columns convert to and from byte offsets in UTF-8 lines; paths convert to and from `file://` URIs, Windows drive paths included
- Nothing drawn; tree-sitter and its grammars stay in the application

### Acceptance criteria

- [x] Unit test: framed messages are read whole, batched and byte by byte, with LF headers, and broken headers are refused
- [x] Unit test: diagnostics, completion, definition, hover, references, rename, code action and signature help messages decode into events; URIs and UTF-16 columns convert both ways
- [x] Unit test: a server's standard error arrives as events and answers reach the client through its process (macOS and Linux); stopping the client returns before the server exits
- [x] Unit test: against `ccu-lsp`, when it is on the PATH, a definition in another file, hover text, completion, references, signature help and a diagnostic after a save arrive (skipped without it)
- [ ] qbed uses the kit's client in place of its own

### Dependencies

- REQ-CORE-008, REQ-APP-003

## REQ-APP-007: Toasts

| Item | Value |
|------|-------|
| ID | REQ-APP-007 |
| Priority | Should |
| Stage | v0.8 |
| Status | Draft |

### Description

- Short notifications stacked in a corner or at the middle of an edge of the window, sent from any handler, as Sonner does: a kind (default, success, info, warning, error, loading), a title, a description, an icon, an action button and a close button
- Each goes after its duration, which waits while the pointer is over the stack; a duration, per toast or for the toaster, can keep toasts until they are dismissed, and a loading toast stays until it is updated to another kind
- Dismissed by hand: the close button, Escape on a focused toast, or the app
- Stacked with the newest in front and older ones peeking out behind it, opening into a list while the pointer is over it, with at most a set number shown; coming in and going with an animation
- Headless: the toaster keeps the toasts and lays out the stack, and the app draws each toast's content, the kit's card or anything else (REQ-EDIT-015)

### Acceptance criteria

- [x] Unit test: a toast goes after its duration and its strings are freed; one kept forever, by itself or by the toaster, stays until dismissed
- [x] Unit test: the pointer over the stack expands it and holds the durations; a loading toast stays until it is updated
- [x] Unit test: the stack shows the newest toasts in order at its position, and the body gets each toast with its custom mark
- [x] `examples/components` shows toasts of each kind, with an action, loading, kept until closed, and custom

### Dependencies

- REQ-EDIT-005, REQ-EDIT-015, REQ-ANIM-001
