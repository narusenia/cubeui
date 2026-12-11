# Components

The kit (`import qbui::kit;`) holds components built from qbui's own elements and the theme, so they follow light and dark themes and theme transitions. Their behavior is in `kit::headless`, on which an app can build controls of its own look ([below](#your-own-look-kitheadless)). `examples/components` shows each of them.

Two kinds:

- **Controls without state** (buttons, checkboxes, radio groups, switches, tabs, tooltips, dialogs) are functions and macros called in render. The app keeps their value and passes it in; they send the app's message when the user changes it.
- **Components with state** (`Slider`, `Scrubber`, `Select`, `ListBox`, `Split`, `TextField`, `Editor`, `MenuBar`, `Toaster`, `Transcript`, `PromptInput`, `DiffView`, `CurveEditor`, `TimelineView`, `RangeSlider`, `Knob`, `ColorPicker`, `GradientEditor`, `NodeEditor`, `FileTree`, `CommandPalette`, `ChartView`) are entities: make one, create it with `qbui::create`, place it with `cx.view(handle)` and read its fields in render, which renders the view again when they change. To run code when the user changes one, see [Changes](#changes).

Every component that takes input is focusable: Tab reaches it, and it shows the theme's `focus` color in its border while it has the focus.

## Changing a component's look

Every styled component draws from a look: a struct of the styles of its parts, with its sizes and icons, made from the theme by `kit::<component>_look(theme)`. To change a row height or a padding, write a `fn` from the theme to the look that takes the kit's and changes those fields, and give it to the component as `look_of`; it is called on each render, so the look follows theme changes and transitions. A component that is an entity has a `look_of` field; one drawn by a function or macro in render takes a `look_of:` argument. `null`, the default, is the kit's look.

```c3
fn kit::FileTreeLook dense_tree(Theme* t) {
	kit::FileTreeLook look = kit::file_tree_look(t);
	look.row_height = 22;
	look.row.gap = look.active_row.gap = t.space;
	return look;
}
kit::FileTree tree = kit::file_tree(folder);
tree.look_of = &dense_tree; // an entity
kit::@dock(cx, self.dock, look_of: &dense_dock ; String id) { ... }; // a macro
```

| Component | Look | Given as |
|---|---|---|
| `Slider`, `Scrubber`, `Select`, `ListBox`, `Split`, `MenuBar`, `FileTree`, `CommandPalette`, `PromptInput` | `SliderLook`, `ScrubberLook`, `SelectLook`, ... from `slider_look`, `select_look`, ... | `look_of` field |
| `@dialog`, `confirm_dialog` | `DialogLook` from `dialog_look` | `look_of:` argument, `Confirm.look_of` |
| `TextField`, `Editor` | `TextLook` (zero fields keep the theme's) | `look_of` field |
| `@tab_strip`, `@dock`, `title_bar`, `toasts` | `TabStripLook`, `DockLook`, `TitleBarLook`, `ToastLook` from `tab_strip_look`, ... | `look_of:` argument |

A look keeps the kit's drawing and changes its styles. To draw a component another way entirely, give it a `skin` of the app's own, or build it on the `headless` macros ([below](#your-own-look-kitheadless)). The types an app names, components, items, messages, looks, `*LookOf` functions and skins, are all in `kit::` (`kit::DockLook` is `kit::headless::DockLook`).

## Buttons

```c3
kit::button(cx, "Save", cx.on_click(&Form.save), PRIMARY);
kit::button(cx, "Delete", cx.on_click(&Form.delete), DANGER, disabled: !self.selected);
kit::button(cx, "New File", cx.on_click(&Form.create), icon: qbui::icon(Lucide.FILE_PLUS));
kit::icon_button(cx, qbui::icon(Lucide.PANEL_LEFT), cx.on_click(&Main.toggle_sidebar), tip: "Toggle Sidebar");
```

- Kinds: `DEFAULT`, `PRIMARY` (the main action), `DANGER` (an action that destroys something), `GHOST` (no background until hovered, for toolbars).
- A click, or Enter or Space while it has the focus, sends the message. A disabled button is faded and sends nothing.
- `icon:` puts an icon before the label, in the label's color. `icon_button` is a square around the icon alone, a `GHOST` unless `kind` says otherwise; `tip:` adds a tooltip naming what it does. Icons are `Icon` values (see [Icons as values](drawing.md#icons-as-values)).

## Checkboxes, radio groups and switches

```c3
kit::checkbox(cx, "Wrap lines", self.wrap, cx.on_click(&Form.toggle_wrap));
kit::toggle_switch(cx, "Notifications", self.notify, cx.on_click(&Form.toggle_notify));
kit::@radio_group(cx, { "Small", "Medium", "Large" }, self.size, &Form.choose_size);
```

- A checkbox and a switch send their message on a click or Space; the app flips its value.
- A radio group runs a method with the chosen index (`fn void Form.choose_size(&self, Cx* cx, usz index)`) on a click, Space, or Up and Down, which wrap around. The arguments after the selected index are those of `cx.on_click` without the index: `&Form.choose_size` for the rendering entity, or `self.form, &Form.choose_size` for another.

## Tabs

```c3
kit::@tabs(cx, { "General", "Editor", "Keys" }, self.tab, &Form.show);
```

The selected tab is underlined in the theme's `primary`. A click, or Left and Right while a tab has the focus, runs the method with the tab's index, named as for a radio group; the app shows the page.

Document tabs, as in an editor, are `kit::@tab_strip(cx, tabs, self.active, &self.tab_scroll, &Main.show, &Main.close_tab, on_add: ...)` over `kit::TabItem`s (`id`, `label`, `detail`, `modified`, and an `icon` before the label, such as `kit::file_icon(label)`): the strip scrolls sideways, each tab has a close button that a middle click also presses, and `on_add` puts a + button after them.

`look_of:` takes a `fn kit::TabStripLook(Theme*)` in place of `kit::tab_strip_look`. `headless::@tab_strip(cx, tabs, self.active, &self.tab_scroll, &Main.show, &Main.close_tab, look; usz index, bool shown) { ... }` keeps that behavior in a `headless::TabStripLook` of the app's own (the strip, tabs shown or not, the marker, label row, icons, titles, modified dot, detail, close and add buttons, dividers), and its body draws each tab's content in the label row; `headless::tab_label(cx, tabs[index], shown, &look, index, &Main.close_tab)` draws the kit's content in that look. `kit::tab_strip_look(theme)` is the kit's.

## Sliders

```c3
Handle{kit::Slider} volume = qbui::create(&app, kit::slider(40, 0, 100, step: 1, width: 200)); // width 0: grows
// in render
cx.view(self.volume);
cx.textf("volume %.0f", self.volume.get(cx).value);
```

- Dragging the thumb or pressing the track sets the value; Left and Down, Right and Up move it by `step` (a hundredth of the range when 0), Home and End to its ends.
- `slider.set(value)` sets it from code, kept within the bounds and on a step.
- `kit::SliderLook` (`kit::slider_look`): the track, the rail, the fill up to the thumb and the thumb, sized from the slider.

## Range sliders and knobs

```c3
Handle{kit::RangeSlider} trim = qbui::create(&app, kit::range_slider(20, 80, 0, 100, step: 1, width: 240));
Handle{kit::Knob} gain = qbui::create(&app, kit::knob(0, -24, 24, step: 0.1));        // a double click sets 0 again
Handle{kit::Knob} pan = qbui::create(&app, kit::knob(0, -1, 1, step: 0.01, around: true));
// in render
cx.view(self.trim);
kit::RangeSlider* r = self.trim.get(cx);   // r.low, r.high
```

- A range slider has two thumbs, `low` and `high`, that keep their order: a press takes the nearer thumb (the high one when both are as near and the press is past them) and drags it up to the other at most. The keys move the thumb pressed last (`high_active`), as on a slider. `set(low, high)`, `set_low` and `set_high` set it from code. It draws in the slider's look, with the fill between the thumbs.
- A knob turns up with a drag up and down with a drag down, `headless::KNOB_TRAVEL` (200) pixels for its whole range and ten times finer with Shift; with `around` it points at the pointer instead. It sweeps three quarters of a circle (`angle()` gives where it points). A double click sets it to `default_value`, its first value unless the app changes it, and the keys move it as on a slider.
- Both send `on_change` when the user moves them. `headless::@range_track` and `headless::@knob_area` are their outer elements, for a skin of the app's own.

## Color pickers and gradient editors

```c3
// in main: the picker makes its hex field and scrubbers in the App
Handle{kit::ColorPicker} picker = qbui::create(&app, kit::color_picker(&app, qbui::rgb(0x3e93de), size: 180));
Handle{kit::GradientEditor} gradient = qbui::create(&app, kit::gradient_editor(g, width: 240));

// in render
self.picker.on_change(cx, &App.picked);   // self.picker.get(cx).color()
cx.view(self.picker);
```

- A `ColorPicker` edits a color as hue, saturation, value and alpha (`Hsva`): a drag on the square sets saturation (along x) and value (up), on the strips hue and alpha. Its hex field takes `#rgb`, `#rgba`, `#rrggbb` or `#rrggbbaa` once what is typed reads as one, and its R, G, B and A scrubbers set the channels; each follows the others. `color()` reads it, and `set(app, color)` sets it from code without a message. A gray keeps the hue it had, and black the saturation, so the marks stay where they were.
- A `GradientEditor` shows its `gradient` (a core `Gradient`) along a strip with a mark under it for each stop. A click on the strip adds a stop in the color the gradient has there, a drag moves a stop and keeps the stops in order, and a drag off the strip or Delete removes it, while two stay. `selected` is the stop the marks show as selected, `color()` its color and `set_color(c)` colors it, such as from a picker; `on_change` sends when a stop is added, moved, removed or selected.
- `headless::hsva_of`, `Hsva.color`, `headless::hex_of`, `headless::parse_hex` and `headless::gradient_add_stop`, `gradient_move_stop`, `gradient_remove_stop` and `gradient_color_at` do the work without drawing.

## Scrubbers

Numbers changed by dragging sideways, as media apps edit properties: one value, or a row of them for the axes of a vector.

```c3
Handle{kit::Scrubber} opacity = qbui::create(&app, kit::scrubber(80, unit: "%", min: 0, max: 100));
Handle{kit::Scrubber} position = qbui::create(&app, kit::scrubbers({
	{ .value = 120, .label = "X", .color = RED },
	{ .value = -40, .label = "Y", .color = GREEN },
	{ .value = 0, .label = "Z", .color = BLUE },
}, step: 0.5, decimals: 1, unit: "px"));
// in render
cx.view(self.position);
double x = self.position.get(cx).value(0);
```

- A drag moves the value by `step` per logical pixel, with Shift ten times finer and Alt ten times coarser; a press that moves less than `SCRUB_THRESHOLD` (3) pixels is a click. Up and Down move the focused axis by a step, with the same modifiers.
- A click or Enter opens a text field over the axis, its number selected: Enter or leaving the field takes a number (the unit may be typed after it), Escape keeps the old value, and Tab and Shift+Tab go on to the next or previous axis.
- Values stay within `min` and `max` (unbounded by default) and are rounded to `decimals`. `scrubber.set(value, axis)` sets one from code; `value(axis)` reads it; `write(axis, &out)` appends it as shown. A `format` (`fn void(double value, DString* out)`) shows it another way, such as a time code; typing still takes a number.
- `on_change` is sent on each step of a drag and `on_commit` once when the drag ends or a typed value or a key's step is taken, so an app can record one undo step for a whole drag; `changed_axis` tells which axis moved.
- A drag hides the pointer once it passes the threshold and goes on past the edge of the screen; a knob's drag up and down does too (`cx.capture_pointer`, see [Input](input.md#raw-pointer-events)).
- `kit::ScrubberLook` (`kit::scrubber_look`): the box around the axes, each axis's field (which also boxes the text field typed in), the `divider` between axes, the `content` row inside a field, the `tag` that holds an axis's icon and label at its left, the `label`, the `number` box (centered in the room left; `.justify = START` puts it right after the label) and the `value` text, and `mark`: how an axis shows its color (`LABEL` colors the label, `BAR` draws a bar of `bar` pixels along the axis's left edge, `NONE`). An axis can also have an `icon` before its label: `{ .label = "W", .icon = qbui::icon(Lucide.ARROW_RIGHT) }`. The axes share the row equally whatever their numbers: a growing `field` without a `basis` starts every axis from `qbui::ZERO`, at least `min_w` (three characters unless the look sets one), and clips, so a longer number does not widen its axis.

## Selects

```c3
Handle{kit::Select} color = qbui::create(&app, kit::select({ "Red", "Green", "Blue" }));
```

- A click, Enter or Space opens the list under it; Up and Down move through it, Enter or a click chooses, Escape or a press outside closes it. While it is closed, Up and Down change the choice at once.
- `select.selected` is the index of the chosen option. The select keeps copies of the options; `select.set_options(options, selected)` puts others in their place.
- `icons:`, one `Icon` per option (in `kit::select` and `set_options`), shows each before its option and the chosen one's in the button.
- The open list is as wide as the select, or its widest option, and at most `select.max_height` (240) tall; it scrolls past that, keeping the highlighted option in view.
- `kit::SelectLook` (`kit::select_look`): the button, the icons, the arrow, the list, the height of an option, options highlighted or not and the check mark.

## List boxes

```c3
Handle{kit::ListBox} files = qbui::create(&app, kit::list_box(names, width: 200, height: 240));
```

- A click, or Up, Down, Home and End while it has the focus, selects an item and scrolls it into view. Only the rows in view render, so long lists stay fast.
- `list.selected` is the index of the selected item. The list box keeps copies of the items; `list.set_items(items, selected)` puts others in their place.
- `icons:`, one `Icon` per item (in `kit::list_box` and `set_items`), shows each before its item.
- `kit::ListBoxLook` (`kit::list_box_look`): the box, the row height, rows selected or not, the icon and the text.

## Tooltips

```c3
kit::@tooltip(cx, "Save the file (Cmd+S)") {
	kit::button(cx, "Save", cx.on_click(&Form.save));
};
```

The text shows in a popup under the element (beside it with `side: RIGHT`) after the pointer rests on it, or the focus is inside it, for `TOOLTIP_DELAY` (500 ms), until the pointer leaves or the focus moves out. The first tooltip keeps a global `kit::Tips` in the App.

## Dialogs

```c3
if (self.confirming) {
	kit::@dialog(cx, "Delete the file?", cx.on_click(&Form.cancel)) {
		cx.text("It cannot be brought back.");
		kit::button(cx, "Delete", cx.on_click(&Form.delete), DANGER);
	};
}
```

A dialog shows its title and body in a panel in the middle of the window. The rest of the window is dimmed and takes no presses while it shows; Escape sends the message given to it, and Enter the `on_confirm` one, unless a focused button or field inside takes it. The app shows it while its own state says so. Its look comes from `look_of` (a `DialogLook` of the scrim, panel and title, from `kit::dialog_look` by default); a dialog of the app's own look calls `headless::@dialog_area(cx, on_close, on_confirm, scrim, panel) { ... }`, which keeps the behavior.

`kit::confirm_dialog(cx, { .title = "Save changes?", .confirm = "Save", .discard = "Don't Save", .on_confirm = ..., .on_cancel = ..., .on_discard = ... })` is a dialog of that kind with its buttons: the primary one and Cancel on the right, a danger one on the far left when `discard` is set. Enter confirms, and `look_of` changes its look.

## Toasts

Short notifications stacked in a corner of the window, in the spirit of Sonner: each goes after its duration, and the app sends them from any handler.

```c3
// in main: .toaster = qbui::create(&app, kit::toaster()),
// in render, in the view that covers the window
kit::toasts(cx, self.toaster);
// in a handler
self.toaster.show(cx, { .title = "Saved", .description = "main.c3", .kind = SUCCESS });
self.toaster.show(cx, { .title = "File deleted", .action = "Undo", .on_action = cx.handler(&Main.undo) });
self.toaster.show(cx, { .title = "Disconnected", .kind = ERROR, .duration = kit::TOAST_FOREVER });
// a loading toast that becomes a success when its work ends
self.building = self.toaster.show(cx, { .title = "Building…", .kind = LOADING });
self.toaster.update(cx, self.building, { .title = "Built", .kind = SUCCESS });
```

- Kinds: `DEFAULT`, `SUCCESS`, `INFO`, `WARNING`, `ERROR`, `LOADING`. The kit's card shows an icon in the kind's color (none for `DEFAULT`; `icon:` sets another), the title over a muted description, an action button when `action` is set, and a close button.
- `toaster.show(cx, toast)` takes a `Toast` literal with the fields it needs (`title`, `description`, `kind`, `duration`, `icon`, `action`, `on_action`, `custom`) and returns the toast's id. `toaster.update(cx, id, toast)` gives a toast new content in its place and starts its duration again; `toaster.dismiss(cx, id)` and `toaster.dismiss_all(cx)` send toasts away. The toaster copies the strings and keeps the action's message; the action button sends it and dismisses the toast.
- Durations: a toast goes after `duration`; 0 takes the toaster's, `kit::toaster(duration)`, which is `TOAST_DURATION` (4 s) by default. `kit::TOAST_FOREVER`, for one toast or as the toaster's duration, keeps toasts until they are dismissed. A `LOADING` toast stays until it is updated to another kind.
- While the pointer is over the stack, it opens from a stack (the newest in front, the two before it peeking out behind, narrower) into a list, and every duration waits; it goes on with what was left when the pointer leaves.
- Toasts come in and go with a slide and a fade (`TOAST_MOTION`, 250 ms). A toast is focusable: a press or Tab gives it the focus, and Escape dismisses it; the close button is reached with Tab, and Enter or Space presses it.
- The stack is laid out as a `ToastStack` says; start from `kit::TOAST_STACK`: `kit::toasts(cx, self.toaster, { ...kit::TOAST_STACK, .position = TOP_CENTER })`. Fields: `position` (`TOP_LEFT`, `TOP_CENTER`, `TOP_RIGHT`, `BOTTOM_LEFT`, `BOTTOM_CENTER`, `BOTTOM_RIGHT`), `offset` from the window's edges (24), `width` of a toast (356), `gap` between toasts in a list (12), `peek`, how far each one behind the front shows (10), `max_shown` (3; older ones wait behind them, with their durations running), and `expand` to keep it a list.
- `kit::toasts(cx, self.toaster, look_of: &my_toast_look)` draws the cards in a look of the app's own.
- What a toast shows is the app's: `kit::@toasts` calls its body for each toast, which draws anything in the toast's element. `kit::toast_card(cx, toaster, toast, look)` draws the kit's card in a `ToastLook` (`kit::toast_look(theme)`, or one changed or made by the app: the card, icon size, icons and colors per kind, title, description, action button and close button, `closable`). `custom:` marks a toast the body draws itself, as Sonner's `toast.custom`:

```c3
kit::ToastLook look = kit::toast_look(cx.theme());
kit::@toasts(cx, self.toaster ; kit::Toast* t) {
	if (t.custom == UPLOAD) {
		draw_upload(cx, t); // any elements
	} else {
		kit::toast_card(cx, self.toaster, t, look);
	}
};
```

## Loading indicators

Functions without state, for work under way, such as an agent's reply:

```c3
kit::shimmer(cx, "Thinking…");                      // a band of light crosses the text
kit::skeleton(cx, { .w = 240, .h = 12 });            // a placeholder box with the same band
kit::spinner(cx);                                    // a turning arc, 16 logical pixels wide
kit::pulse_dots(cx);                                 // three dots that brighten one after another
kit::progress_bar(cx, 0.6);                          // grows to its parent's width, 4 tall
kit::progress_ring(cx, used / limit, size: 20);      // filled clockwise from the top
```

- The animated ones read the frame time and render their entity again on the next frame while they are shown, and stop asking once the render leaves them out. A view that is costly to render can put them in a small view of their own.
- `shimmer` colors each character with a run, from `base` (the muted text color) to `highlight` (the text color); `skeleton` moves a gradient from `hover` to `border`. The band crosses in `kit::SHIMMER_PERIOD` (1.8 seconds); a spinner turns in `kit::SPINNER_PERIOD`.
- The fraction of `progress_bar` and `progress_ring` is clamped to 0 to 1. Colors default to the theme's primary over its hover or border color.

## Collapsible sections

```c3
// fields: bool reasoning_open; Measure reasoning;
kit::@collapsible(cx, "Thought for 4 seconds", self.reasoning_open, cx.on_click(&Main.toggle_reasoning), &self.reasoning,
		muted: true) {
	cx.text(self.reasoning_text, { .color = t.muted });
};
```

- A header with a chevron and the title opens and closes the body by a click, Enter or Space, through the app's handler, which flips the app's `open`. Closed content is not rendered.
- With a `Measure` the app keeps for it, the body's height moves over `headless::COLLAPSE_TIME` (200 milliseconds) as it opens and closes; at rest it takes the content's height, so content that grows while open, such as streamed text, is not cut. Without one it opens at once.
- `headless::@collapse(cx, open, &measure) { ... }` is the moving content alone, under a header of the app's own.

## Chat transcripts

```c3
Handle{kit::Transcript} transcript = qbui::create(&app, kit::transcript(60)); // estimated message height
// in render
kit::@transcript(cx, self.transcript, self.messages.len(), { .px = 24 }; sz row) {
	self.message(cx, row);
};
```

- Messages render at their natural height; only those in view are rendered, and their heights are measured as they show, with the estimate standing in for the rest. The region grows to fill its parent unless the style sets `h`.
- It follows the end: content added to the last message, or new messages, keep the view at the end. Scrolling up stops it and shows a "Latest" button over the foot, which goes back to the end (`transcript.jump_to_end`); scrolling back to the end follows again. `following` tells which.
- `headless::@transcript` is the same without the button. The transcript is an entity that is not placed with `cx.view`: the app lays it out in its own render, which renders again when it changes.

## Prompt input

```c3
Handle{kit::PromptInput} prompt = qbui::create(&app, kit::prompt_input(&app, "Ask anything", max_lines: 8));
// in render
self.prompt.on_submit(cx, &Chat.sent);   // read prompt.sent and prompt.sent_attachments
self.prompt.on_stop(cx, &Chat.stop);
cx.view(self.prompt);
```

- An editor without line numbers in a box with a send button: Enter sends, Shift+Enter starts a new line, and Enter while an input method composes finishes the composition. It grows with its lines up to `max_lines`, then scrolls; `placeholder` shows while it is empty.
- A send moves the text and the attachments to `sent` and `sent_attachments` and empties the field; there is nothing to send without text or an attachment.
- Files dropped on it are attachments, shown as chips whose button removes them; `prompt.attach(path)` adds one from code.
- While the app sets `running`, the send button is a stop button that sends `on_stop`, and Enter does not send.
- `look_of` changes the box, the chips and the placeholder (`kit::prompt_input_look`). A `skin` of the app's own draws the whole prompt: it lays out `kit::@prompt_box(cx, style) { ... }`, which sends on Enter, takes dropped files and focuses the field when pressed, and `kit::prompt_field(cx, self, placeholder)`, the field that grows with its lines; its buttons send `cx.on_click(&PromptInput.submit)`, `&PromptInput.stop` and `&PromptInput.remove_attachment`.

## Tool calls

```c3
kit::ToolCall call = { "read_file", "README.md", RUNNING, 0 };   // name, summary, state, time taken
kit::@tool_call(cx, call, self.open, cx.on_click(&Chat.toggle_tool), &self.tool_measure) {
	cx.text(arguments);
	cx.text(result);
};
```

- The header shows a mark of the state (`WAITING` a clock, `RUNNING` a spinner with the name shimmering, `DONE` a check, `FAILED` a cross), the name, the summary and, once finished, the time taken. Clicking it sends the handler, which flips the app's `open`; the body shows under it, moving as with collapsible sections.
- A waiting call can carry buttons to allow or deny it in its body.

## Markdown

```c3
// fields: markdown::Document doc = markdown::document();   free it with doc.free()
self.doc.append(chunk);                      // as a reply streams in: only the last block is parsed again
// in render
kit::@markdown(cx, &self.doc, { .mono = self.mono, .bold = self.bold }; sz block) {
	kit::icon_button(cx, qbui::icon(Lucide.COPY), cx.on_click(&Chat.copy, block), tip: "Copy");
};
```

- `libs/markdown` (module `markdown`, no dependencies) parses ATX headings, paragraphs, fenced code, quotes, bulleted, numbered and task lists nested by indentation, tables with alignment, thematic breaks, and inline strong, emphasis, code, links, strikethrough and backslash escapes. Each block holds its text with the markup taken out and `spans` over it; `markdown::parse(text)` reads a whole text.
- `kit::@markdown` draws the blocks in a column. The body draws the right end of each code block's header, such as a copy button (`cx.copy(doc.blocks[block].content.text)`); leave it empty for none. A fence that has not closed yet is drawn as code.
- `kit::MarkdownLook` gives the fonts for code (`mono`), strong text and table headers (`bold`) and emphasis (`italic`), and a `highlight` for code blocks (`fn void(void* data, String lang, String code, List{TextRun}* runs)`). Without a bold font, strong text takes the text color. `kit::markdown_runs(&block.content, &look, theme)` gives the runs of one block's text for a view of the app's own.

## Diffs

```c3
Handle{kit::DiffView} edit = qbui::create(cx, kit::diff_view(old, new, side_by_side: false, context: 3, font: self.mono));
// in render
edit.on_decide(cx, &Chat.decided);      // read `decided` and `diff.hunks[decided].state`
cx.view(edit);
// once the changes are decided
String text = edit.get(cx).diff.merged(mem);     // accepted hunks' new lines, the old lines of the rest
```

- `headless::diff_texts(old, new)` compares two texts by lines with Myers's algorithm and gives a `TextDiff`: every line in order (`SAME`, `REMOVED` or `ADDED`, with its numbers in both texts), and the `hunks`, runs of changed lines, removed before added. In a replaced line the part that differs from its pair (between what the two start and end with alike) is `mark_start` to `mark_end`.
- `kit::diff_view` shows a diff in one column, or the old text beside the new with `side_by_side`. Each hunk has a header with its size and Reject and Accept; the choice is kept in the hunk's `state` and sent to `on_decide`. Unchanged runs keep `context` lines next to each hunk and fold the rest into a line that opens them.
- `TextDiff.merged(allocator)` gives the text with the new lines of accepted hunks and the old lines of the others, for writing the result.

## Pan and zoom views

```c3
// fields: Handle{kit::PanZoom} graph = qbui::create(&app, kit::pan_zoom(60, flip_y: true, zoom_y: false));
kit::@pan_zoom(cx, self.graph, { .w = 560, .h = 300 }; kit::PanZoom* v) {
	cx.canvas({ .grow = 1 }, &draw_graph, (Graph) { v.x, v.y });   // draw with v.x.to_view, v.y.to_view
};
self.graph.get(cx).fit(0, -1, 10, 1, margin: 16);                 // show a content rectangle
```

- A `PanZoom` has an axis for x and one for y (`ViewAxis`): its `scale` (view pixels per content unit), its `offset` (the content value at the view's left or top edge), limits, whether the wheel zooms it (`zoom_x`, `zoom_y`) and, for y, whether values grow up (`flip_y`). `to_view` and `to_content` convert, `zoom_at` scales keeping a point in place, `pan` moves, `fit` shows a range and `visible` gives the range in view to draw.
- The wheel zooms around the pointer; a middle drag, or a left drag while Space is held and the view has the focus, pans. The content's pointer handlers get the other presses and pass on (`cx.propagate()`) those they do not use.
- `kit::@pan_zoom` adds rulers along the top and left edges (`rulers: false` for none), and `headless::@pan_zoom` is the region alone. `headless::@ticks(&v.x, size, spacing; double value, double at)` runs for each tick at least `spacing` pixels apart, at 1, 2 or 5 times a power of ten, for grid lines; `headless::tick_decimals(step)` gives the decimals its labels need.

## Curve editors

```c3
// in main: the view, then the editor with its curves, times snapping to frames at 30 a second and values to whole numbers
kit::CurveEditor ed = kit::curve_editor(&app, kit::pan_zoom(120, flip_y: true), frame: 1.0 / 30, value_step: 1);
ed.edit.add("x", qbui::rgb(0xe5484d), kit::headless::keyframe(0, 0, ease: 1), kit::headless::keyframe(4, 560, ease: 1));
Handle{kit::CurveEditor} curves = qbui::create(&app, ed);

// in render
self.curves.on_commit(cx, &App.keep_undo_step);
cx.view(self.curves);
double x = self.curves.get(cx).edit.curves[0].value_at(self.time);
```

- `kit::curve_editor`, `kit::timeline_view` and `kit::node_editor` take the App or a Cx and a `PanZoom` value (each has a default: `pan_zoom(flip_y: true)`, `pan_zoom(zoom_y: false)`, `pan_zoom(min_scale: 0.5, max_scale: 2)`); the editor makes it an entity, its `view`, and releases it with itself.
- A `Curve` has a name, a color and its `Keyframe`s in order of time. A key has a time and a value, handles before and after it as offsets (`in_time`, `in_value`, `out_time`, `out_value`), how the segment to the next key goes (`interp`: `BEZIER`, `LINEAR` or `CONSTANT`), and whether its handles are `broken`. `headless::keyframe(time, value, ease:, interp:)` makes one with flat handles `ease` long. `value_at(time)` gives the curve's value, holding the first and the last key's value outside them; the handles' times are kept between their keys so that a curve has one value at each time.
- A press selects a key, with Shift it joins or leaves the selection, and a drag moves the selected keys, the held one snapping to `frame` and `value_step` and the others moving as far. A drag from an empty place selects the keys in a box. The selected keys show their handles: a drag on one turns the other to stay on a line with it, and with Alt breaks them. A double click on a curve adds a key on it, and Delete or Backspace deletes the selected keys. The wheel and a middle drag zoom and pan as in a pan and zoom view.
- `on_change` sends on every step of a drag, and `on_commit` once a change is done: at the end of a drag that changed a key and after an add or a delete, for an undo history. The app reads and changes `edit.curves` itself, and calls `notify` on the handle after a change of its own.
- `has_playhead` and `playhead` draw a line at a time, as a player sets it. `headless::CurveEdit` holds the curves and the edits without drawing (`select_box`, `press_key`, `move_keys`, `press_handle`, `move_handle`, `add_key`, `delete_selected`), for an editor of another look.

## Timelines

```c3
// in main: a view that zooms only in time, then the timeline with its tracks, snapping to frames at 30 a second
kit::TimelineView tl = kit::timeline_view(&app, kit::pan_zoom(60, zoom_y: false), frame: 1.0 / 30);
tl.edit.add("Title", { .start = 0, .end = 4, .name = "intro", .color = qbui::rgb(0xe5484d) });
Handle{kit::TimelineView} timeline = qbui::create(&app, tl);

// in render
self.timeline.on_seek(cx, &App.seek);                // read edit.playhead
cx.view(self.timeline);
```

- A `TimelineTrack` has a name, `TimelineClip`s in order of time that do not overlap, and `muted` and `locked`, which its header's buttons switch. A clip has a `start` and an `end` in seconds, a name and a color. `track.visible(from, to)` gives the index range of the clips that reach into a span, by halving, so the timeline lays out only the clips in view, and an app finds the clip at a time the same way.
- The ruler shows time codes (`headless::timecode(seconds, fps)`: `1:05`, or `1:05:12` with frames). A press or a drag on it moves the playhead, as do Left and Right by a frame (Shift: ten) and Home; each move sends `on_seek`. The app moves the playhead while it plays by setting `edit.playhead` and calling `notify` on the handle.
- A press selects a clip, Shift adds it or takes it out, and a drag moves the selected clips together; within a few pixels of a clip's ends a drag trims it. Moves and trims snap to the playhead and to other clips' edges within 8 pixels, and otherwise to frames, and stop where clips would overlap; a clip stays at least a frame long. A drag from an empty place selects the clips in a box. A locked track's clips are not selected or moved.
- `on_change` sends on every step of a drag and after a switch, and `on_commit` at the end of a drag that changed a clip and after a switch. `headless::TimelineEdit` holds the tracks and the edits without drawing (`select_box`, `press_clip`, `drag_to`, `seek`), for a timeline of another look.

## Property inspectors

```c3
// field: Handle{kit::PropertyInspector} props = qbui::create(&app, kit::property_inspector(120));
kit::@property_inspector(cx, self.props, { .w = 320 }) {
	kit::@property_group(cx, self.props, 0, "Transform") {
		kit::@property_row(cx, self.props, "X", self.keyed(X) ? ON : OFF, cx.on_click(&App.toggle_key, X)) {
			cx.view(self.x);                       // any editor: a scrubber, a check box, a select, a text field
		};
	};
};
```

- Every row of an inspector shares its label column's width (`label_width`); a drag on the line after any label changes it, between `min_label` and `max_label`, and sends `on_change`.
- `@property_group` is a collapsible section (as `@collapsible`) whose open state the inspector keeps, by the group's index.
- A row with a `KeyState` other than `NONE` has a keyframe button at its end: a filled diamond for `ON`, a key at the current time, and an outline for `OFF`, an animated property without one; it sends `on_key`.

## Charts

```c3
double[12] visits = { 42, 48, 61, 58, 72, 90, 104, 98, 83, 70, 55, 63 };
String[12] months = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" };
kit::ChartSeries[1] series = { { .name = "Visits", .values = &visits } };
self.chart = qbui::create(app, kit::chart(AREA, series[..], months[..]));
// render: cx.view(self.chart);   in a table cell: kit::sparkline(cx, visits[..]);
```

- `kit::chart(kind, series, labels, width, height)` draws `LINE`, `AREA`, `BAR` (the series side by side in each band) or `PIE` (the first series, a slice per value, named by `labels`), with a grid of round values (`headless::chart_ticks`), the labels under the plot and a legend of the series' names. `width` 0 fills the parent and `height` 0 takes the look's.
- The pointer over the plot shows the values of the label under it, or of the slice, in a tooltip; `hover` is one more than its index, 0 when none.
- The chart keeps copies of the series and labels it is given, freed with its entity, so they may come from temporaries. Create an entity from a chart once: a second entity of the same value would free the copies again. A `source` signal is not copied: the series it holds must live as long as the chart, such as fields of an entity.
- Set `source` to a `Signal{kit::ChartSeries[]}` to draw what it holds: setting the signal, or `notify` after changing the numbers in place, draws the chart again.
- Series without a `color` take the look's palette in order. The look is `kit::ChartLook` (`kit::chart_look`): the box, the plot's height and the room for labels, the grid, text and line colors and sizes, the gap between bands, the palette, the legend and the tooltip.
- `kit::sparkline(cx, values, style, color)` draws a small line without axes.
- `headless::ChartView` holds the data and the pointer; a skin of the app's own lays out `@chart_area(cx, chart, style, insets)` around its plot, and `chart.plot()` gives where the plot lies in it.

## Level meters and waveforms

```c3
// field: kit::LevelMeter meter = kit::headless::level_meter(-60, yellow: -12, red: -3);
self.meter.feed(level_db, cx.frame_time());                         // as the audio arrives
kit::level_meter_view(cx, self.meter, { .w = 8, .h = 120 });
kit::waveform(cx, self.samples[..], per_pixel: 48000 / pixels_a_second, style: { .grow = 1, .h = 40 });
```

- A `LevelMeter` holds a level in dBFS and its peak, which rises at once and falls to the level after `hold`. It shows `floor` to 0 dBFS in green, yellow from `yellow` and red from `red`, dim above the level, with a line at the peak; `zone` and `fraction` give where a level lies.
- `kit::waveform` draws samples of -1 to 1 as a line for each pixel column from its lowest to its highest sample (`headless::reduce_waveform`), only for the columns in view. A timeline's clip with `samples` and a `sample_rate` draws them behind its name, from the clip's start, at the timeline's zoom.

## Node editors

```c3
kit::NodeEditor nodes = kit::node_editor(app);
int noise = nodes.graph.add("Noise", 20, 30, outputs: { "value" });
int mix = nodes.graph.add("Mix", 240, 70, { "a", "b", "amount" }, { "color" });
nodes.graph.connect(noise, 0, mix, 2);
self.nodes = qbui::create(app, nodes);
// render: cx.view(self.nodes); self.nodes.on_commit(cx, &App.graph_changed);
```

- A `NodeGraph` (`kit::headless`) holds the nodes, each with a title, named inputs and outputs and a place in content units, and the links from an output to an input. An output feeds any number of inputs, an input takes one link (`connect` replaces the old one), and `connect` refuses a link that would close a loop. `delete_selected` removes nodes with their links and renumbers the rest.
- `kit::node_editor` draws it in a pan and zoom view whose zoom scales the nodes: a press selects a node (Shift adds), a drag moves the selection, a drag from a port draws a wire to the port of the other kind it is dropped on, a drag from a linked input moves its link, a drag from an empty place selects in a box, and Delete or Backspace deletes. `on_change` comes on every step, `on_commit` when a change is done.
- The skin records where it laid out each node (`box`) and port (`ports`) in a `Measure`, so wires are drawn between the ports' real places and a skin of the app's own can do the same.
- A drawing of the app's own moves the graph with its methods: `select(node, add)`, `select_none`, `select_box(x0, y0, x1, y1, add)` over the measured boxes, `move_selected(dx, dy)` in content units, `raise(node)`, which draws it last and returns its new index, and for wires `start_wire(node, port, output, x, y)` on a press on a port, `wire_x`, `wire_y` moved with the pointer, and `end_wire(x, y, reach)` on the release, which links to the port of the other kind within `reach` (`port_near` finds it) and tells whether it did. `port_at` gives a port's `Measure`, `link_into` the link into an input, and `disconnect` removes it.

## Split panes and docked panels

```c3
// in main
Main main = {
	.sidebar = qbui::create(&app, kit::split(200, min: 120, min_other: 240)),
	.panel = qbui::create(&app, kit::split(140, sized: SECOND, vertical: true)),
};
// in render
kit::@split(cx, self.sidebar; int side) {
	if (side == 0) {
		kit::@panel(cx, self.sidebar, { "Explorer" }, 0, &Main.show_tab) { ... };
	} else {
		cx.view(self.editor);
	}
};
```

- A `Split` holds two panes in a row, or a column with `vertical`. Its `sized` pane (`FIRST` or `SECOND`) is `size` logical pixels along the axis and the other takes the rest. Dragging the splitter between them resizes them, never below `min` and `min_other`, also when the window shrinks.
- `kit::@split` lays it out: its body renders pane 0 (left or top), then pane 1. Splits nest.
- `kit::SplitLook` (`kit::split_look`) holds the splitter's style. A skin of its own draws the splitter with `headless::@splitter`, whose body renders inside the `SPLITTER`-wide grip with whether the pointer is over it or drags it: a 1 px line in a 5 px grip, as in an editor.
- A collapsed split shows only the other pane. `cx.on_click(split, kit::SplitToggle.TOGGLE)` collapses or opens it, from a menu item or a button.
- `kit::@panel` is a docked panel for the sized pane: tabs and a Hide button (`hide:` sets its label) that collapses its split, over the page of the selected tab.

## Docks the user rearranges

A `Dock` holds panels in groups of tabs, in nested splits. The user drags a tab onto another tab to reorder within a group, to the middle of a group to join it, to a side of a group or the outer edge of the dock to split, or onto a side stripe to attach it there; while a tab is dragged, the target drop region is outlined. A group left without tabs goes, and its split gives the room to the other child.

```c3
kit::Dock dock = kit::dock();
dock.add_center("editor"); // the main area: no tab when alone, never dragged or hidden
dock.add("files", "Files", qbui::icon(Lucide.FOLDER), LEFT); // a stable id and the tab's title, copied as `open` copies them
dock.set_title(dock.find("files"), "Explorer"); // update a panel title at runtime (e.g. when changing locale)
if (catch dock.load(saved)) dock.load(DEFAULT_LAYOUT)!!;
.dock = qbui::create(&app, dock),

kit::@dock(cx, self.dock ; String id) {
	switch (id) {
		case "files": cx.view(self.files);
		default: cx.view(self.editor);
	}
};
```

- `dock.add(id, title, icon, stripe)` takes an optional `Icon` shown before the title, and a side (`LEFT`, `RIGHT`, `TOP` or `BOTTOM`) whose stripe gets a toggle button for the panel, as an IDE's tool windows have; the button shows the icon (else the title) and the title as a tooltip. Stripes on the left and right are columns beside the dock; those on the top and bottom are rows between them, with tooltips under the top one's buttons and over the bottom one's at the window's bottom edge.
- A toggle button, or `cx.on_click(dock, &Dock.toggle, panel)` from a menu or a key, hides a showing panel and shows a hidden one; `dock.set_hidden(panel, hidden)` does it from code and `dock.showing(panel)` tells. A hidden panel has no tab and keeps its place in its group, so it comes back where it was; a group of hidden panels takes no room, and its split gives it to the other side.
- With `sheet: true`, the panel is never in a group: its toggle button floats it as a sheet over the panes from its stripe's side, taking no room: from the left or right as tall as the panes and as wide as the look's `sheet.w`, from the top or bottom as wide as the panes and as tall as `sheet.h`. The pin button in its header pins it there, as a column beside the panes (a row above or below them) that takes room, in place of a sheet pinned on that side before. The column starts `pinned.w` wide and the row `pinned.h` tall, and dragging the line beside it resizes it, leaving the panes at least `DOCK_MIN`; `dock.pinned_size[side.ordinal]` keeps the width or height (not saved with the layout yet; which sheets are pinned is); the button of a pinned sheet floats it again. The toggle button shows and hides a pinned sheet as well, which stays pinned. Its toggle button, `dock.close_sheet`, or Escape inside it closes a floating sheet; a press outside it does not.
- `dock.add_center(id)` registers the main area, such as an editor's own tabs: alone in its group it has no dock tab, it is never dragged or hidden, and tabs dropped on its group split the group instead of joining it.
- Documents, such as open files, come and go at run time, apart from the tool panels above:

  ```c3
  int doc = d.open(path, "main.c3", kit::file_icon("main.c3"), detail: "src"); // copied; an open id is shown again
  d.panels[doc].modified = editor.modified(); // a dot before the title
  d.rename(doc, "app.c3", "src", id: new_path); // after Save As
  self.dock.on_close(cx, &Main.close_document); // in render, beside kit::@dock
  fn void Main.close_document(&self, Cx* cx) { /* ask to save, then */ kit::Dock* d = self.dock.edit(cx); d.remove(d.closing); }
  ```

  A document's tab has its icon, a modified dot, its title, a muted detail and a close button, as `@tab_strip` draws one, and a strip with more tabs than room scrolls sideways. The close button and a middle click send the handler of `dock.on_close` with `dock.closing` set; without one the document closes at once. A right click on a tab sends the handler of `dock.on_menu` with `dock.menu_panel` set, for the app to open a context menu with `cx.show_menu` (close others, copy path), as the file tree's rows do. `dock.on_change(cx, on)` sends its handler when the user makes another document `active`, by clicking, dropping or closing a tab; `open`, `remove` and other calls from code send nothing. `open` puts it in the group of `dock.active`, the document shown last, else the center panel's, or in the `group` given. Documents are only in editor groups, the center panel's and those that hold documents: their tabs are dropped in the middle or on a side of one, and tool panels split editor groups but do not join them. Closing or dragging away a group's last document closes the group, except the last editor group, which stays and shows the center panel, the app's empty view. Indices stay valid while others close; a closed document's slot is used by the next `open`. `dock.activate(panel)` shows a panel in its group from code and makes a document the active one, without a `Cx` and without sending `on_change`; `cx.on_click(dock, &Dock.show, panel)` does it as the user's choice.
- New panels go to the first group as its last tab. `dock.move(panel, group, side)` moves one from code; `dock.find(id)` gives a panel's index.
- `dock.save(allocator)` writes the layout as JSON, a split as `{"split": "row" or "column", "share": 0.5, "first": ..., "second": ...}` and a group as `{"tabs": [ids], "shown": id, "hidden": [ids], "pinned": [ids]}`; `dock.load(text)` reads it back. Ids it does not know are dropped, and panels it does not place go to the first group (documents to the center panel's); documents are saved by id in their groups like the others, so an app that opens its files before `load` gets their splits back, and the groups of files it does not open go; the active document stays active, unless the layout places it in a group that shows another; text that is not a layout is an error (`NOT_A_DOCK_LAYOUT` or the JSON reader's) and leaves the dock as it was. Where the text is kept is the app's choice: `examples/editor` keeps it in the user's config folder.
- Splits in a dock are proportional; a panel that must keep its size in logical pixels stays in a `Split` outside the dock.
- Groups are 1 px lines apart (`DOCK_LINE`), with a `SPLITTER` wide grip over each line; the line takes `.hover` of its style while the grip is hovered or dragged. `kit::@dock` takes `look_of:`, and `headless::@dock` a `DockLook`: a `TabStripLook` held inline for the tabs (tabs shown or not, the marker across the shown one, icons, titles shown or not, dividers, and a document tab's label row, modified dot, detail and close button with its icon; `look.title` is `look.tab_strip.title`), then the strip of a group's tabs and the rule under it, a tool panel tab's own `label`, the documents' strip, stripes, toggle buttons (showing or not) and their tooltips, sheets floating and pinned, with their header and pin button and its icons, lines, grips, drop zones and the preview of a drop; `kit::dock_look(theme)` is the kit's, drawn as `@tab_strip` draws tabs.

## File tree

```c3
// in main: .files = qbui::create(&app, kit::file_tree(folder)),
self.files.on_change(cx, &Main.open_chosen); // reads self.files.get(cx).selected_path
self.files.on_menu(cx, &Main.file_menu); // reads menu_path and calls cx.show_menu
cx.view(self.files);
```

The files and folders under a folder, folders first, without `.git` and `.DS_Store`. A folder is read when it is opened. A click on a file makes it the active one, highlighted, and sends the change; `set_active(path)` highlights the file an app shows, `load(folder)` shows another folder, and `refresh()` reads the folders in view again after files changed on disk, keeping open the folders that were, the scroll and the active file. A right click on a row sends `on_menu` with its path in `menu_path`, for the app to open a context menu with `cx.show_menu`, as the dock's document tabs do.

Set `ignore_of`, a `fn bool(void* data, FileTreeRow* row)` that gets the tree's `hook_data`, to choose which entries are skipped, such as build output; it replaces `kit::ignored_by_default` (`.git` and `.DS_Store`), which it can call for those. Call `refresh()` after changing it.

Set `decor_of`, a `fn FileDecor(void* data, FileTreeRow* row)` that gets `hook_data` too, to mark rows, such as by their Git status: a `FileDecor`'s `color` tints the row's name and its `badge`, a short text such as `"M"` drawn at the end of the row. A skin of the app's own reads it with `tree.decor(index)`.

A file's row shows `kit::file_icon(name)`, an icon by its extension (code, data, configuration, text, images, archives, shell scripts, else a plain file). Set `icon_of`, a `fn Icon(FileTreeRow* row)`, to choose others; a zero `Icon` from it falls back to `file_icon`.

`kit::FileTreeLook` (`kit::file_tree_look`): the line shown with no folder or an empty one, the list, the row height and the indent of a level, rows active or not, the chevron, folder and file icons, the names and the badge. `kit::FileTree` is `headless::FileTree`; `kit::file_tree` gives it the kit's skin (`kit::file_tree_skin`), which draws in that look. `headless::file_tree(folder)` has none, for a skin of the app's own that draws its rows with `@file_tree_list` and `@file_tree_row` (see [below](#your-own-look-kitheadless)).

## Fuzzy matching

`kit::fuzzy_match(query, candidate, &positions)` tells whether the query's characters appear in order in the candidate, ignoring case and the query's spaces, with a score that favors path and word starts, camelCase, runs and the file name; `positions` gets the matched byte offsets to highlight. `kit::fuzzy_rank(query, candidates, &out)` keeps the matches, best first (shorter, then earlier, on a tie); an empty query keeps them all in order. `kit::highlighted_text(cx, text, positions, normal, accent, font_size)` shows a candidate in one row with the matched characters in `accent`, as the command palette does; each offset colors a whole UTF-8 character.

## Command palette

```c3
// in main: .palette = qbui::create(&app, kit::command_palette(&app)),
self.palette.on_change(cx, &Main.run_chosen); // reads self.palette.get(cx).chosen
self.palette.get(cx).open_items(cx, items); // kit::PaletteItem: label, detail, shortcut, search_text, disabled, icon
cx.view(self.palette);
```

A search field over the items in a dialog near the top of the window. Typing narrows them with `fuzzy_rank` and highlights the matched characters; Up, Down, Page Up and Page Down move, Enter or a click chooses and sends the change, and Escape or a click outside sends the handler of `handle.on_dismiss(cx, on)`. `kit::format_chord("primary+s")` writes a chord as the platform shows it, in the temp allocator or the one given last.

`kit::CommandPaletteLook` (`kit::command_palette_look`) holds its sizes (the panel's width and offset from the top, the list's height, the row height, the label's font size), which also lay out the list, and the styles of the scrim, panel, header, search icon, rule, list, rows highlighted or not, items, labels, matched characters, details, key caps and the line shown when nothing matches. Sizes given to `kit::command_palette(&app, { .row_height = 26 })` still apply where `look_of` is not set. `kit::CommandPalette` is `headless::CommandPalette`, with its filtering, keys and messages; `kit::command_palette` gives it the kit's skin (`kit::command_palette_skin`) and its search field a look. A skin of the app's own draws custom rows:

```c3
fn void my_palette(headless::CommandPalette* self, Cx* cx) {
	headless::@palette(cx, self, SCRIM, PANEL) {
		cx.view(self.input); // the search field, a TextField with a look of its own
		headless::@palette_list(cx, self, LIST ; sz row) {
			headless::@palette_row(cx, self, ROW, row ; headless::PaletteItem* item, bool highlighted) {
				cx.text(item.label, { .color = highlighted ? ACCENT : TEXT });
			};
		};
	};
}
headless::CommandPalette palette = headless::command_palette(&app);
palette.skin = &my_palette;
```

## Title bar of the app's own

```c3
// in main: WindowOptions { .titlebar = kit::title_bar_frame(), .traffic_lights = kit::TRAFFIC_LIGHTS }
kit::title_bar(cx, { .title = "qbed", .detail = "main.c3", .on_minimize = cx.on_click(&Main.minimize), .on_maximize = ..., .on_close = ... });
```

A bar `TITLE_BAR_HEIGHT` tall that drags the window, with a line under it. On macOS the window keeps its traffic lights over a transparent title bar and the bar leaves them room; elsewhere the window has no frame and the bar draws minimize, maximize and close buttons, each shown when its handler is set. The handlers call `cx.minimize_window()`, `cx.toggle_maximized()` and `cx.request_close()`.

`kit::title_bar(cx, bar, look_of: &my_title_bar_look)` draws it in a look of the app's own. `headless::@title_bar(cx, bar, look) { ... }` keeps the dragging, the room for the macOS buttons and the window buttons in a `headless::TitleBarLook` of the app's own, and its body draws the content, such as a search field; `headless::title_bar(cx, bar, look)` draws the title, detail and modified dot in that look. `kit::title_bar_look(theme)` is the kit's.

## Changes

```c3
fn void Main.volume_changed(&self, Cx* cx) => save_volume(self.volume.get(cx).value);

// in render, where the slider is placed
self.volume.on_change(cx, &Main.volume_changed);
cx.view(self.volume);
```

A component tells the app what the user did through a method of its handle, called in the render that places it with the arguments `cx.on_click` takes (a method, a method and an argument, a message, or a handle first): `self.volume.on_change(cx, &Main.volume_changed);`. An `On` made already, such as one a component got from its own caller, works too. `handle.on_change(cx, ...)` keeps the message in a `Slider`, `Select`, `ListBox`, `TextField`, `Editor`, `FileTree`, `CommandPalette`, `Dock`, `CurveEditor`, `TimelineView`, `RangeSlider`, `Knob`, `ColorPicker` or `GradientEditor`, which sends it each time the user changes the value: moves the slider, chooses another option or item, edits the text, clicks a file, confirms a command or makes another document active, or moves a key or a clip. The other notifications take the same form: `scrubber.on_commit`, `curve_editor.on_commit`, `timeline.on_commit`, `timeline.on_seek`, `palette.on_dismiss`, `diff_view.on_decide`, `dock.on_close`, `dock.on_menu`, `file_tree.on_menu`, `editor.on_completion_asked`, `editor.on_hover_asked`. The `Kept` field a notification fills is named for the event: `changed`, `dismissed`, `close_asked`, `menu_asked`, `completion_asked`, `hover_asked`. These methods do not make the view that calls them render again when the component changes (it reads the component with `peek`). Values set from code (`set`, `set_options`, `set_items`, `set_text`) send nothing. Under it, `cx.keep(&kept, on)` copies a handler's message into a `Kept` that outlives the render, and `cx.send(kept)` queues it.

To change a component from a handler and render it again, use `handle.edit(cx)`: `kit::Editor* e = handle.edit(cx); e.wrap = !e.wrap;`.

## Language servers

```c3
import qbui::kit::lsp;

// in a handler of the entity that owns the client
self.lsp = lsp::run(cx, { "ccu-lsp" }, root, &Workspace.lsp_output, cwd: root)!;
String uri = lsp::path_to_uri(mem, file_path);
self.lsp.did_open(uri, "c3", 1, text)!;
long id = self.lsp.request_completion(uri, { .line = 3, .character = 12 })!;

fn void Workspace.lsp_output(&self, Cx* cx, ProcessOutput output) {
	List{lsp::LspEvent} events;
	events.init(mem);
	self.lsp.receive(output, &events); // free each event with `ev.free(mem)`, the client's allocator
	...
}

self.lsp.stop(); // returns at once
```

`qbui::kit::lsp` runs a language server as a child process of an entity (see [running programs](entities.md#running-programs)) and talks the Language Server Protocol to it over its standard input and output. It draws nothing. `lsp::run(cx, command, root, &T.method)` starts the server, with `cwd:` and `env:` as in a `Command`, and sends `initialize`; the method gets each `ProcessOutput` of the server and hands it to `receive`, which decodes the server's messages, answers its requests and `initialize`, and appends events: `DIAGNOSTICS` (`uri`, `diagnostics`), `COMPLETION` (`completions`), `DEFINITION` and `REFERENCES` (`locations`), `HOVER` (`hover`, Markdown), `RENAME` (`edits`, each a `TextEdit` with its `uri`), `CODE_ACTION` (`actions`, each with a `title`, `kind`, `preferred` and `edits`), `SIGNATURE_HELP` (`signature_help`: `signatures` with their `label`, `documentation` and `parameters`, and the active signature and parameter), `ERROR` (`error_message`), `STDERR` (`line`, a line the server wrote to its standard error, for an output panel) and `SERVER_EXITED`. `is_ready()` turns true once the server answered `initialize`, and `is_trigger_char(ch)` tells the server's completion trigger characters. `did_open`, `did_change` (the whole text), `did_save` and `did_close` notify it; `request_completion`, `request_definition`, `request_hover`, `request_references`, `request_rename`, `request_code_action` (with the diagnostics of the range) and `request_signature_help` return the request's id, which comes back in the event that answers it. The app applies the edits of a rename or a code action itself. Code actions that only run a command on the server are left out. `stop` sends `shutdown` and `exit` and frees the client at once; the server is killed if it has not exited 300 ms later, and when the entity is released.

`lsp::start(command, root, allocator)`, `read_next_frame` and `process_frame` are the older form, deprecated: the app reads frames on a worker of its own, the server's standard error is dropped, and `stop` waits for the server.

Positions are LSP's: zero-based lines and UTF-16 columns. `lsp::utf16_col_to_byte(line, col)` and `lsp::byte_to_utf16_col(line, byte)` convert within a line of UTF-8; `lsp::path_to_uri` and `lsp::uri_to_path` convert `file://` URIs, Windows drive paths included. The JSON builders (`build_*`) and `decode_lsp_message(allocator, payload, kind)` are public for apps that send other requests.

`qbui::kit::jsonrpc` holds the framing under it: `FrameReader` (`init(allocator)`, `feed(bytes)`, `next_frame(allocator)`, which gives `NOT_FOUND` until a whole message arrived and `INVALID_FRAME` for broken headers or a body over `MAX_FRAME_BYTES`), `frame_message(allocator, body)` to write one, and `append_json_string(&out, value)` to quote a string into JSON.

## Your own look: kit::headless

`qbui::kit::headless` (`import qbui::kit::headless;`) is the kit without a look: focus, keys, pointer handling and messages. The kit's components are built on it, and an app builds controls of its own look on it the same way.

```c3
// a button: your style and children, the kit's Enter, Space and click
headless::@button(cx, PILL, cx.on_click(&Form.save)) {
	cx.text("Save", { .color = WHITE });
};
// a switch: the body draws the state
headless::@toggle(cx, TRACK, self.on, cx.on_click(&Form.flip); bool on) {
	cx.box({ .w = 18, .h = 18, .x = on ? 20 : 0, .rounded = 9, .bg = WHITE });
};
// a radio group or tabs: one element each, laid out by the app
foreach (i, label : SIZES) {
	headless::@radio(cx, ROW, i, SIZES.len, self.size, &Form.choose_size; bool chosen) { ... };
}
```

- Controls without state: `@button`, `@toggle` (checkboxes and switches), `@radio`, `@tab`; `@tooltip_area`, whose body gets whether the tooltip shows and draws it in a `cx.@popup`; `@modal`, the scrim of a dialog, and `@dialog_area`, a dialog's scrim and panel with Escape and Enter.
- Without state as well: `@tab_strip`, whose body draws each tab's content, and `@title_bar`, whose body draws its content, each with a look of the app's own (`TabStripLook`, `TitleBarLook`).
- Property inspectors: `headless::PropertyInspector` keeps the label column's width and the closed groups; an app lays out rows of its own look with `@label_divider(cx, handle, style) { ... }`, the line after a label that drags the width. Node graphs: `headless::NodeGraph` keeps the nodes, links, selection and drags that `kit::NodeEditor` draws.
- Toasts: `headless::Toaster` keeps the toasts (`toaster`, and the handle's `show`, `update`, `dismiss` and `dismiss_all`, which take a `headless::Toast` with the content) and their timers; `headless::@toaster(cx, toaster, stack ; Toast* t)` lays out the stack and calls its body for each toast, with no look of its own. `kit::@toasts` is the same macro, and `kit::toasts` draws every toast with `toast_card`.
- Components with state (`Slider`, `Scrubber`, `Select`, `ListBox`, `Split`, `MenuBar`, `FileTree`, `CommandPalette`, `RangeSlider`, `Knob`, `ChartView`) are `headless` types (`kit::Slider` is `headless::Slider`) that render with their `skin`, a function with the component as `self`; without one they draw nothing. `kit::slider` and its siblings set the kit's skin (`kit::slider_skin`, ...), which draws in the component's `look_of`, else the kit's look. A skin replaces the drawing; to change only sizes and styles, set `look_of` ([above](#changing-a-components-look)). A skin of your own builds its elements with the macros that put the component's handlers on them:

```c3
fn void bars(headless::Slider* self, Cx* cx) {
	headless::@slider_track(cx, self, { .h = 24, .flex = ROW, .gap = 3 }; float at) {
		for (int i = 0; i < 10; i++) cx.box({ .w = 14, .h = 8 + i * 1.6f, .bg = i < self.fraction() * 10 ? ON : OFF });
	};
}
headless::Slider level = headless::slider(6, 0, 10, 1, width: 170);
level.skin = &bars;
```

| Component | Macros for its skin |
|---|---|
| `Slider` | `@slider_track` (the body gets where the thumb is; `slider.thumb` is its width for the pointer) |
| Collapsible section | a header of your own, such as `@button`, and `@collapse` for the content |
| `Scrubber` | an `@scrub_axis` for each axis (it holds the text field while the axis is typed in; the body draws the label and `write(axis, &out)`) |
| `Select` | `@select_button`, and while `open`, `@select_list` holding an `@option` for each option |
| `ListBox` | `@list_box` holding an `@list_row` for each row in view |
| `Split` | `@splitter` (the panes are laid out by `@split`) |
| `RangeSlider` | `@range_track` (the body gets where the low and high thumbs are) |
| `ChartView` | `@chart_area` (the body draws the plot inside the insets; `chart.plot()` gives where) |
| `Knob` | `@knob_area` (the body draws the knob; `angle()` gives where it points) |
| `Dock` | a `DockLook` given to `@dock` |
| `MenuBar` | `@menu_title`, `@menu_popup`, `@menu_item` |
| `FileTree` | `@file_tree_list` holding an `@file_tree_row` for each row in view (the body gets the row and whether it is the active file; the row takes clicks and right clicks) |
| `CommandPalette` | `@palette` (the scrim and panel with the keys), holding `cx.view(palette.input)` and `@palette_list` with an `@palette_row` for each match |

- `TextField` and `Editor` draw their text, caret, selection and input method composition themselves (`kit::TextField` is `headless::TextField`, which the palette's search field is). Their `look` (`kit::TextLook`) sets the style of their box (with `own_box`) and the colors of the text, the placeholder or line numbers, the selection and the caret. An editor's `completion_look` does the same for its completion list: the list's box (with `own_box`; its `max_h` and `max_w` bound the list, which scrolls), the color of the words and the background of the chosen one. To follow theme changes, set `look_of` (and the editor's `completion_look_of`) to a `fn TextLook(Theme* theme)`: the component makes its look from the current theme on each render.

## Text fields, the code editor and menus

See [Elements](elements.md#text-fields) for `TextField`, [Code editor](elements.md#code-editor) for `Editor`, and [Menus](elements.md#menus) for `MenuBar`. The menus' look is `kit::MenuBarLook` (`kit::menu_bar_look`): the bar, titles, open menus, separators, items (a disabled one loses `hover` and `cursor`), the check mark or icon, labels, keys, and `format_keys` to show keys as `kit::format_chord` writes them.
