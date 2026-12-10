# KIT requirements (components for agent and media apps)

Components added to the kit in v0.9 for two kinds of application: an AI agent's chat (REQ-KIT-001 to 008) and editors of media, such as video and animation (REQ-KIT-009 to 015). Each is headless with a skin, like the components of REQ-EDIT-015, and is proven in an example of its kind: `examples/agent_chat` and `examples/motion`.

## REQ-KIT-001: Loading indicators: shimmer, skeleton, spinner and progress

| Item | Value |
|------|-------|
| ID | REQ-KIT-001 |
| Priority | Must |
| Stage | v0.9 |
| Status | Draft |

### Description

- A shimmer: a band of light that sweeps across text or a box while something works, such as an agent's "Thinking…" line, at a set speed and width, over the theme's colors
- A skeleton: placeholder boxes and lines in the shape of content still loading, which can shimmer
- A spinner and pulsing dots for waits of unknown length, and a progress bar and ring for known amounts, such as how much of a model's context is used
- Each renders frames only while it is shown and stops when it leaves the tree (REQ-ANIM-001)

### Acceptance criteria

- [x] Unit test: a shimmer requests frames while shown and none after it is removed
- [x] Unit test: a progress ring draws the share it is given, clamped to 0 to 1
- [x] `examples/components` shows a shimmering line, a skeleton, a spinner and progress

### Dependencies

- REQ-ANIM-001
- REQ-EDIT-014
- REQ-EDIT-015

## REQ-KIT-002: Collapsible sections

| Item | Value |
|------|-------|
| ID | REQ-KIT-002 |
| Priority | Must |
| Stage | v0.9 |
| Status | Draft |

### Description

- A header that opens and closes the content under it, with a chevron, by click, Enter or Space, its height animated
- Open or closed is kept by the app or by the section; the content is not rendered while closed
- Used for an agent's reasoning, a tool call's details and groups of an inspector

### Acceptance criteria

- [x] Unit test: a click and Enter toggle it and send its message; closed content is not in the tree
- [x] Unit test: the height animates between closed and the content's height

### Dependencies

- REQ-ANIM-007
- REQ-INPUT-003

## REQ-KIT-003: Scrubbers: numbers changed by dragging, for one value and for several axes

| Item | Value |
|------|-------|
| ID | REQ-KIT-003 |
| Priority | Must |
| Stage | v0.9 |
| Status | Draft |

### Description

- A number field that changes its value when dragged sideways, by a step per logical pixel: Shift drags finer and Alt coarser; a click or Enter turns it into a text field to type the value, and Escape restores it
- A range, a step, a number of decimals, a unit shown after the number (`px`, `%`, `°`, `s`) and a format of the app's own, such as a time code
- Up and Down change the value by a step while it is focused; the scroll wheel does not, so a scrolling inspector does not change values
- An n-axis scrubber: one row of scrubbers for a vector, such as X, Y and Z or R, G, B and A, each with a short colored label; dragging a label changes that axis, Tab moves between axes, and a message tells which axis changed
- Messages while dragging and once when the drag ends, so an app can record one undo step for the whole drag
- With REQ-INPUT-008 the pointer is hidden and a drag goes on past the edge of the screen; without it the drag stops at the edge

### Acceptance criteria

- [x] Unit test: a drag of n pixels changes the value by n steps, finer with Shift and coarser with Alt, clamped to the range
- [x] Unit test: a click opens typing; Enter takes a valid number and Escape restores the old value
- [x] Unit test: an n-axis scrubber with three axes changes only the dragged axis, Tab moves between them, and the end of a drag is sent once
- [ ] `examples/motion` edits a position (X, Y, Z), a rotation and an opacity with scrubbers

### Dependencies

- REQ-EDIT-015
- REQ-INPUT-007
- REQ-INPUT-008

## REQ-KIT-004: Chat transcript

| Item | Value |
|------|-------|
| ID | REQ-KIT-004 |
| Priority | Must |
| Stage | v0.9 |
| Status | Draft |

### Description

- A list of messages that follows the newest content while it streams in, and stops following when the user scrolls up, showing a button that goes back to the end
- Only the messages in view are rendered, with heights measured as they come into view, so long conversations stay fast
- Messages of the user, the assistant and tools look different through the app's skin; the transcript does not know what a message holds

### Acceptance criteria

- [x] Unit test: content added at the end keeps the view at the end; after scrolling up it does not, and the button returns to the end
- [x] Unit test: with a thousand messages only the ones in view are rendered
- [x] `examples/agent_chat` streams a scripted reply into the transcript

### Dependencies

- REQ-EDIT-004
- REQ-EDIT-015

## REQ-KIT-005: Prompt input

| Item | Value |
|------|-------|
| ID | REQ-KIT-005 |
| Priority | Must |
| Stage | v0.9 |
| Status | Draft |

### Description

- A multi-line field that grows with its text up to a set number of lines, then scrolls
- Enter sends and Shift+Enter adds a line, unless an input method is composing; while a reply runs the send button becomes a stop button
- Attachments shown as removable chips above the text, such as files dropped on it (REQ-INPUT-006)
- Built on the editor or the text field (REQ-EDIT-006), so it keeps their input method and editing keys

### Acceptance criteria

- [x] Unit test: Enter sends and clears; Shift+Enter and Enter while composing add a line or finish the composition
- [x] Unit test: the field grows by line up to its limit
- [x] Unit test: a dropped file becomes a chip and its close button removes it

### Dependencies

- REQ-EDIT-006
- REQ-INPUT-006
- REQ-TEXT-006

## REQ-KIT-006: Tool call cards

| Item | Value |
|------|-------|
| ID | REQ-KIT-006 |
| Priority | Should |
| Stage | v0.9 |
| Status | Draft |

### Description

- A card for one call of an agent's tool: its name, a short summary of the arguments, its state (waiting, running, done, failed) with a mark and the time it took, and its arguments and result in a collapsible section (REQ-KIT-002)
- Running cards shimmer (REQ-KIT-001); a card can carry buttons, such as to allow or deny the call

### Acceptance criteria

- [x] Unit test: each state shows its mark; a running card animates and a finished one does not
- [x] `examples/agent_chat` shows calls that succeed, fail and wait for permission

### Dependencies

- REQ-KIT-001
- REQ-KIT-002

## REQ-KIT-007: Markdown that can stream

| Item | Value |
|------|-------|
| ID | REQ-KIT-007 |
| Priority | Should |
| Stage | v0.9 |
| Status | Draft |

### Description

- Markdown (CommonMark with tables, task lists and strikethrough) shown as styled text: headings, emphasis, inline code, links, lists, quotes, tables, rules and code blocks with syntax colors from the app and a copy button
- Text appended while it streams in is parsed again only from the last block that can change, and an unclosed construct, such as a code fence, is shown as it will look when it closes
- The parser is a member of its own (`libs/markdown`) that does not import qbui, like `libs/flex`; qbui's kit renders its tree
- Selecting and copying text across blocks

### Acceptance criteria

- [x] Unit test: the parser's output for the CommonMark examples it supports
- [x] Unit test: appending text a few characters at a time gives the same tree as parsing the whole text, and does not parse earlier blocks again
- [x] `examples/agent_chat` streams a reply with a list, a table and a code block

### Dependencies

- REQ-TEXT-003
- REQ-EDIT-006

## REQ-KIT-008: Diff view

| Item | Value |
|------|-------|
| ID | REQ-KIT-008 |
| Priority | Should |
| Stage | v0.9 |
| Status | Draft |

### Description

- Two texts shown as a diff, in one column or side by side, with added and removed lines colored and changes inside a line marked
- Each change can be accepted or rejected, and the app is told which, such as for an agent's proposed edits or qbed's Git changes
- Unchanged runs of lines fold to a line that opens them

### Acceptance criteria

- [x] Unit test: the diff of two texts gives the expected hunks, and accepting or rejecting a hunk sends its message
- [x] `examples/agent_chat` shows an edit proposed by the scripted agent

### Dependencies

- REQ-EDIT-006
- REQ-EDIT-007

## REQ-KIT-009: Range sliders and knobs

| Item | Value |
|------|-------|
| ID | REQ-KIT-009 |
| Priority | Should |
| Stage | v0.9 |
| Status | Draft |

### Description

- A slider with two thumbs for a range, such as in and out points, that cannot cross
- A knob turned by dragging up and down or around it, with Shift finer, a double click resetting it to its default, and the same keys as a slider

### Acceptance criteria

- [x] Unit test: the thumbs keep their order and the range's bounds; a knob's drag and keys change it, and a double click resets it

### Dependencies

- REQ-EDIT-015

## REQ-KIT-010: Color picker and gradient editor

| Item | Value |
|------|-------|
| ID | REQ-KIT-010 |
| Priority | Should |
| Stage | v0.9 |
| Status | Draft |

### Description

- A color picker: a saturation and value square, hue and alpha strips, a hex field and scrubbers for the channels (REQ-KIT-003), in a popup or inline
- A gradient editor: a strip of the gradient with stops that are added by a click, moved by a drag, removed by dragging off or Delete, and colored with the picker

### Acceptance criteria

- [x] Unit test: a drag on the square and strips gives the expected color, and the hex field round-trips it
- [x] Unit test: stops are added, moved in order and removed
- [x] `examples/motion` edits a layer's color and gradient

### Dependencies

- REQ-KIT-003
- REQ-EDIT-005
- REQ-EDIT-016

## REQ-KIT-011: Property inspector

| Item | Value |
|------|-------|
| ID | REQ-KIT-011 |
| Priority | Should |
| Stage | v0.9 |
| Status | Draft |

### Description

- Rows of a label and an editor (scrubber, color, check box, select, text), with the labels in one column whose width can be dragged
- Groups that collapse (REQ-KIT-002), and a keyframe button per row that shows whether the property has a key at the current time

### Acceptance criteria

- [x] Unit test: the label column's width is shared by every row and changes by a drag
- [x] `examples/motion` shows a layer's properties in an inspector

### Dependencies

- REQ-KIT-002
- REQ-KIT-003

## REQ-KIT-012: Pan and zoom view

| Item | Value |
|------|-------|
| ID | REQ-KIT-012 |
| Priority | Must |
| Stage | v0.9 |
| Status | Draft |

### Description

- A region showing content at a scale and an offset: the wheel zooms around the pointer, a middle drag or a drag with Space held pans, and the view can fit a rectangle
- Separate scales for x and y, for graphs and timelines, with limits
- Converts between view and content coordinates, and gives the content the visible range so it draws only what is in view
- Rulers along its edges with ticks that change step with the scale

### Acceptance criteria

- [x] Unit test: zooming around a point keeps that point under the pointer; panning and fitting give the expected offset and scale
- [x] Unit test: the conversion round-trips, and ruler ticks keep a readable spacing at each scale

### Dependencies

- REQ-GFX-012
- REQ-INPUT-007

## REQ-KIT-013: Curve editor

| Item | Value |
|------|-------|
| ID | REQ-KIT-013 |
| Priority | Should |
| Stage | v0.9 |
| Status | Draft |

### Description

- Keyframes of one or more curves over time in a pan and zoom view (REQ-KIT-012): points with Bézier handles, linear and constant segments, and a curve per channel in its own color
- Selecting points by click and by a box, moving them with snapping to frames and values, editing handles that stay aligned or break, and adding and deleting points
- Messages for each change and at the end of a drag, so the app keeps the keyframes and the undo history

### Acceptance criteria

- [x] Unit test: the curve's value at a time matches the segments' interpolation
- [x] Unit test: box selection, moves with snapping and handle edits give the expected keyframes
- [x] `examples/motion` animates a layer's position with the curve editor

### Dependencies

- REQ-KIT-012
- REQ-GFX-012
- REQ-ANIM-003

## REQ-KIT-014: Timeline

| Item | Value |
|------|-------|
| ID | REQ-KIT-014 |
| Priority | Should |
| Stage | v0.9 |
| Status | Draft |

### Description

- Tracks of clips over time in a pan and zoom view (REQ-KIT-012): a ruler with time codes, a playhead that is dragged or moved by keys, clips moved and trimmed at either end, and snapping to the playhead and other clips' edges
- Selecting clips by click and by a box, and moving several at once; track headers with a name and buttons, such as mute and lock
- Only the clips in view are rendered, so a timeline with thousands of clips stays fast

### Acceptance criteria

- [x] Unit test: moving and trimming clips with snapping gives the expected times; clips do not overlap on a track
- [x] Unit test: with thousands of clips only the ones in view are rendered
- [x] `examples/motion` plays a few layers on a timeline with the curve editor beside it

### Dependencies

- REQ-KIT-012

## REQ-KIT-015: Level meters and waveforms

| Item | Value |
|------|-------|
| ID | REQ-KIT-015 |
| Priority | Could |
| Stage | v0.9 |
| Status | Draft |

### Description

- A level meter with a peak hold, in green, yellow and red zones, for audio levels
- A waveform drawn from the app's samples at the scale of the view, as the background of a timeline's clip

### Acceptance criteria

- [x] Unit test: the meter's zones and peak hold; the waveform reduces samples to one column per pixel

### Dependencies

- REQ-GFX-012
- REQ-KIT-012

## REQ-KIT-016: Node editor

| Item | Value |
|------|-------|
| ID | REQ-KIT-016 |
| Priority | Could |
| Stage | v0.9 |
| Status | Draft |

### Description

- Nodes with named inputs and outputs, placed in a pan and zoom view and linked by wires, as in shader, audio and compositing graphs
- Nodes move by dragging and are selected by a press, with Shift, or in a box; wires are drawn from port to port, and a linked input's wire can be moved; selected nodes are deleted with their links
- Headless, with a skin; the links never close a loop

### Acceptance criteria

- [x] Unit test: links replace an input's old link and refuse loops; deleting renumbers nodes and links; a wire links to the nearest port of the other kind
- [x] Unit test: a node editor moves a node by dragging, links ports by a wire and deletes the selection
- [x] The components gallery shows a node editor

### Dependencies

- REQ-KIT-012
- REQ-GFX-012

## REQ-KIT-017: Charts

| Item | Value |
|------|-------|
| ID | REQ-KIT-017 |
| Priority | Could |
| Stage | v0.10 |
| Status | Draft |

### Description

- Line, area, bar and pie charts, and a sparkline, with axes, ticks, a legend and the value under the pointer in a tooltip (from REQ-FUT-008)
- Data from a slice or a signal: a chart given a signal draws again when it is set
- Headless, with a skin; drawn on a canvas (REQ-GFX-012)

### Acceptance criteria

- [x] Unit test: ticks fall on round values over a range, and the value under the pointer is the nearest point, band or slice; a chart given a signal draws again when it is notified
- [ ] An image test of `examples/dashboard` draws an area, a bar and a pie chart on macOS, Linux and Windows
- [x] The components gallery shows each kind, one of them following a signal

### Dependencies

- REQ-GFX-012
- REQ-CORE-014
