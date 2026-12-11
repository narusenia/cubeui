# Elements

A view's `render` builds an element tree with macro methods on `Cx`. The nesting in the code is the nesting on screen. Every element takes a [Style](style.md) as a struct literal.

```c3
fn void Card.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN, .gap = 8, .p = 16, .rounded = 12, .bg = cx.theme().surface }) {
		cx.text(self.title, { .font_size = 20 });
		cx.textf("%d items", self.count, style: { .color = cx.theme().muted });
		cx.box({ .h = 1, .bg = cx.theme().border }); // a divider
		cx.image(self.picture, { .w = 120 });
	};
}
```

| Macro | Element |
|---|---|
| `cx.@div(style) { ... };` | A box with children. Note the `;` after the body |
| `cx.box(style)` | A box without children: spacers, dividers, swatches |
| `cx.text(s, style)` | Text that wraps to the width it gets |
| `cx.textf(format, args..., style: style)` | Formatted text, as `string::format` formats it; the style comes last, named |
| `cx.image(image, style)` | An image loaded with `app.load_image` |
| `cx.external_texture(texture, style)` | An externally rendered GPU texture (`ExternalTexture { .handle, .width, .height }`) composited without CPU readback |
| `cx.shader(shader, style, a:, b:, animated:)` | An element colored by a custom Slang shader from `app.shader` (see `examples/shader`) |
| `cx.@shader(effect, style, a:, b:) { ... };` | An effect over the children: they are drawn first into a texture as large as the element, and the shader reads it with `content(uv)` from `tools/shaders/qbui.slang`, like a CSS filter; layout and clicks stay with the children |
| `cx.icon(icon, style)` | An SVG icon in the style's color (see [Icons and canvases](drawing.md)) |
| `cx.canvas(style, &T.draw[, arg])` | An element a method draws paths, rectangles and text into after layout (see [Icons and canvases](drawing.md#canvases)) |
| `cx.view(handle)` | The tree of another view (see [Nested views](entities.md#nested-views)) |

The style argument is optional for `@div`, `box`, `text` and `image`: `cx.@div() { ... };`, `cx.text("Hi");`.

A `return` inside the body of `cx.@div`, `cx.@popup`, a shader element or a list row returns from the render function and still closes the element, so what the caller draws next stays its sibling. The kit's `@dock` body does not, as it walks its tree with explicit opens and closes: do not return from it.

Each element remembers the source file and line it was made on. The layout overlay and `dump` show them (see [Debugging](app.md#debugging)), and qbui uses them, with the element's place among its siblings, to recognise the same element in the next render (for clicks, hovering and transitions).

## div and box

`@div` is the general container. Its children are laid out with flex layout: in a row by default, in a column with `.flex = COLUMN` (see [Styles and layout](style.md#layout)).

`box` is a `@div` without a body. It is shorter for leaves:

```c3
cx.box({ .w = 8, .h = 8, .rounded = 4, .bg = color }); // a dot
cx.box({ .grow = 1 });                                   // a spacer that takes the room left in a row
```

## text and textf

```c3
cx.text("Hello, qbui", { .font_size = 24, .color = cx.theme().text });
cx.textf("%d of %d done", done, total, style: { .color = cx.theme().muted });
```

- Text wraps at spaces to the width its parent gives it, and at any character in scripts without spaces (Japanese, Chinese). Line breaks (`\n`) start a new line. A tab (`\t`) moves to the next stop, every four spaces of the font, or as many as `app.set_tab_stop(font_id, spaces)` (or `cx.set_tab_stop` from a handler) sets. Right-to-left scripts (Hebrew, Arabic) are reordered as the Unicode bidirectional algorithm says. Emoji come in color from the system's emoji font, through the font fallback.
- `font_size`, `color` and `line_height` that a text does not set come from the nearest ancestor that sets them, then from the theme (`font_size`, `text`) and the font's own line height. So a container can set the color of all the text in it.
- `.nowrap = true` keeps it on one line, as wide as the text. `.ellipsis = true` keeps it on one line, no wider than its parent allows, and ends it with "…" where it does not fit. `.max_lines = 3` lets it wrap into three lines at most, the last ending with "…".
- `text` copies the string into the render's arena, so a temporary string is fine. `textf` formats into the same arena.
- Characters that the loaded font lacks are drawn with fallback fonts (see [Fonts](app.md#fonts)).
- `cx.styled_text(s, runs)` styles byte ranges of one text with `TextRun`s, sorted and apart: `color`, `background` (as high as the line), `underline`, `wavy` (a wavy underline, as under errors) `underline_color` (zero = the run's color) and `font` (a `FontId` from `app.add_font`, set at the element's size and line spacing, such as a monospace font for code; 0 = the element's font). A run with a font of its own is shaped, measured and wrapped in it; an ellipsis still cuts by the element's font. `qbui::overlay_run(&runs, run)` lays a run over a list of such runs, as find matches or diagnostics over syntax colors: it splits the runs it crosses, gives the parts under it its non-zero fields (a non-zero `font` too), fills the bytes no run covered, and keeps the list sorted and apart.

## image

```c3
Image logo = app.load_image("assets/logo.png")!!; // once, for example in main

cx.image(self.logo, { });           // as many logical pixels as the image has pixels
cx.image(self.logo, { .w = 64 });   // 64 wide; the height keeps the aspect ratio
cx.image(self.logo, { .w = 64, .h = 32, .rounded = 8 });
```

`load_image` decodes a PNG into the App's image atlas (2048 × 2048 pixels); the image lives until the App is freed. It fails with `IMAGE_UNREADABLE` or `IMAGE_ATLAS_FULL`. Keep the `Image` value in an entity or a global. An image made for 2x displays loads with its scale, `app.load_image("assets/logo@2x.png", 2)`: it takes half its pixels in logical pixels, so it is as large as the 1x image and sharp on a 2x display.

`cx.external_texture(tex, style)` composites a caller-owned GPU texture (`id<MTLTexture>` on macOS Metal) directly in the quad pass, respecting rounded corners, clipping, fade and layout sizing; `cx.scale()` returns the current window's physical-to-logical pixel scale (1 when headless).

## Text fields

A text field is an entity of its own from the kit (`import qbui::kit;`), made with `kit::text_field` and placed with `cx.view`:

```c3
struct Form {
	Handle{kit::TextField} name;
}

// in main
Form form = { .name = qbui::create(&app, kit::text_field("", "Your name")) };
qbui::create{Form}(&app, form);

// in Form.render
cx.view(self.name);
String name = self.name.get(cx).text(); // also renders the form again when the field changes
```

- `text_field(text, placeholder, width)` makes a one-line field with `text` in it (its memory comes from `allocator:`, `mem` by default), `width` wide or, with 0, as wide as its parent lets it grow. Text wider than the field scrolls sideways with the caret. `field.text()` is what it holds, and `field.set_text(text)` replaces it.
- It takes the focus when pressed or reached with Tab, shows a blinking caret, selects with the pointer (double-click: a word, and a drag after it whole words; triple-click: everything) and with Shift, and supports undo, redo, the clipboard and input methods (Japanese, Chinese).
- `text()` is the text; `selection()` the selected bytes. `replace_selection(s)` inserts text as if typed. `act(cx, action)` runs a `TextAction` (`SELECT_ALL`, `UNDO`, ...).
- To change a field from a handler and render it again, use `self.name.edit(cx).set_text("");`. To run a method that takes a `Cx`, such as `act`, use `self.name.@update(cx; c, f) { f.act(c, SELECT_ALL); };`.
- Its keys come from a keymap that can be bound over: `field.keymap.bind("ctrl+h", BACKSPACE)!!;` (see [Key bindings](input.md#key-bindings)).

## Code editor

`kit::editor(text, font, font_size)` makes a multi-line editor for code, placed with `cx.view` like a text field. Its text is a `rope::Buffer` (`editor.buffer.text`); `editor.text(allocator)` copies it out.

- Line numbers, a monospace font from `app.add_font` or `app.add_system_font`, lines that wrap at its width (`editor.wrap = false` keeps them whole), and only the lines in view rendered.
- Tabs and whitespace: Tab inserts `editor.tab_width` spaces (4), or a tab character with `editor.hard_tabs`; a tab shows as wide as the font's tab stop (`app.set_tab_stop`). `editor.show_whitespace` draws spaces as faint dots and tabs as faint lines across their width: `NONE` (the default), `SELECTION` (only inside selections), `BOUNDARY` (all but single spaces between words: tabs, leading and trailing whitespace, and runs of two or more) or `ALL` (`kit::WhitespaceMarks`). `editor.show_indent_guides` draws a faint vertical line where each indent level of a line's leading whitespace starts (every `tab_width` spaces, or at each tab); also off by default. Enter starts the new line with the leading whitespace of the caret's line, and one level more (a tab or `tab_width` spaces) when the text before the caret ends in `{`, `(` or `[`; the line break and the indent undo as one step. `editor.auto_indent = false` makes Enter put in only the line break. `editor.match_brackets` outlines the bracket (`()`, `[]`, `{}`) just before the primary caret, or else just after it, and its pair, looking up to 50,000 bytes away; brackets in strings and comments count too, since the editor does not know the syntax. It is off by default.
- Carets from code: `editor.caret()` is the primary caret's byte offset and `editor.selection()` its `Selection` (`anchor`, `caret`). `editor.select(anchor, caret)` leaves one caret there, selecting from `anchor`, and scrolls it into view on the next render; `reveal: false` leaves the scroll alone. `editor.reveal_caret()` scrolls the primary caret into view on the next render, or, before the editor was ever laid out, on the first render after a layout sized it, so a caret set as a file opens lands in view. Render the editor again to show the change: `handle.edit(cx).select(at, at);`.
- `editor.hide_line_numbers` drops the gutter of line numbers, as in a prompt or a note.
- Several carets: Alt-click, or Cmd+Alt+Up and Down (Ctrl+Alt off macOS), add one; Escape keeps the primary one, collapses a selection and closes the hover popup, and when there is nothing to do goes up to the app, such as to close its find bar. Typing, Enter, Tab and Backspace act at each.
- Up and Down move by wrapped rows, to the same x. Alt+Left and Right (Ctrl off macOS) move by words, with Shift they select, and Alt+Backspace and Alt+Delete delete a word. Dragging selects, a double press selects a word and a triple press a line, and dragging after them extends by words or lines.
- Input methods: the composition shows at the primary caret, underlined, with the part being converted underlined thicker.
- A paste with as many lines as there are carets puts one line at each; otherwise the whole text goes in at every caret.
- Undo and redo take back or make again what one key did at all the carets, and put the carets back.
- Its keys come from `editor.keymap`, bound to the same `TextAction`s as a text field's: the editor does every one, and a text field ignores the ones for lines, several carets, `NEWLINE`, `TAB` and `COMPLETE`. `kit::bind_editor_keys(&keys)` binds the editor's defaults in another `Keymap{TextAction}`, so an app can rebuild a keymap from them (`keys.clear()` first) and bind the user's chords over them; `kit::text_action_named("delete_word_left")` finds an action by its enum name in any case, as a key binding file writes it.
- `editor.set_text(text)` replaces everything (as when opening a file), `editor.modified()` tells whether the text differs from where `editor.mark_saved()` was last called, and undoing back to that point counts as unmodified.
- Gutter marks: `editor.marker` draws the marks of one line, `fn void(void* data, Cx* cx, sz row)` with the editor's `hook_data`, in a column `marker_width` wide left of the line numbers, such as a diagnostic's icon in a `kit::@tooltip`. Handlers made there belong to the editor.
- Syntax colors: `editor.highlight` is a function that appends the runs of one line, `fn void(void* data, Editor* editor, Theme* theme, sz row, String line, List{TextRun}* runs)`, with the editor's `hook_data`, the editor itself (to read its carets and selections, such as to mark matching brackets; not to change it) and the line's number. The line is the text's own, without an input method's composition. The editor ignores a run's `font`, since its carets are measured in its own font. `editor.buffer.on_change` (with the same `hook_data`) is told of every edit, undo and redo as a `rope::Change` (bytes, lines and columns before and after, as tree-sitter takes them), so the highlighter can keep a syntax tree or the state of comments over several lines; `set_text` reports one change of the whole text. `examples/editor` colors C3 with block comments this way. One `hook_data` serves the three hooks, so an app sets and clears it once. The editor sets `buffer.change_data` to `hook_data` itself.
- Word completion: Ctrl+Space, or typing a word when `editor.complete_words` is set, opens a list under the primary caret of the words near it that start the same way (above the caret near the bottom of the window). Up and Down choose, Page Up and Page Down choose a page away, Enter or Tab puts the rest of the word in at every caret, Escape closes it. The list shows `kit::COMPLETION_ROWS` rows (10) and scrolls to keep the chosen one in view, rendering only the rows in view; it is as wide as its widest item up to `kit::COMPLETION_MAX_WIDTH` (480), and a longer label or detail ends in "…". A box of its own (`completion_look.own_box`) sets other bounds with `max_h` and `max_w`.
- Completion by the app, such as from a language server: with `editor.app_completes`, Ctrl+Space, a typed character of `editor.complete_after` (such as `"."`), typing a word when `complete_words` is set, and typing while the list is open send the message of `handle.on_completion_asked(cx, on)`. The app answers, also later, with `editor.show_completions(items, from)`: `kit::Completion`s (`label`, a muted `detail`, `insert` when it differs from the label, and an `icon` before the label, such as one for the kind of symbol) that replace the text from byte `from` up to the caret.
- Hover: when the pointer rests on the text for `kit::HOVER_DELAY` (500 ms), the editor sets `hover_at` to the byte under it and sends the message of `handle.on_hover_asked(cx, on)`. `editor.show_hover(text)` then shows the text in a popup under that byte, and `editor.show_hover(text, runs)` paints parts of it with `TextRun`s as `cx.styled_text` does, so an app can show Markdown or code it parsed and colored itself, with signatures in a monospace font (`TextRun.font`), until the pointer leaves the word, leaves the editor, or a key is pressed; render the editor again to show it (`handle.notify(cx)`).

## Popups

`cx.@popup` makes an element that floats above the whole tree, next to the element it is made in: for completion lists, hover information, context menus and tooltips.

```c3
cx.@div(BUTTON, cx.on_click(&Demo.toggle_menu)) {
	cx.text("File");
	if (self.menu_open) {
		cx.@popup({ .side = BELOW, .gap = 4 }, MENU, cx.on_dismiss(&Demo.close_menu)) {
			cx.text("Open…");
		};
	}
};
```

- A popup takes the size of its content and no room in the layout. `side` is `BELOW` (flipped above when there is no room below), `RIGHT` (flipped to the left), `COVER` (the whole window, for dialogs and the scrim behind them; Tab then moves the focus only among the elements inside it), or `INSIDE` (inside the anchor, `gap` from its edges, at `align`: `{ 1, 1 }` is the bottom-right corner, `{ 0.5f, 0 }` the middle of the top edge; with `.in_window = true`, a corner of the window, as for toasts); it stays inside the window.
- Its anchor is the element it is made in, or a box in it: `{ .x = caret.x, .y = caret.y, .w = 1, .h = caret.h }` places a completion list at a caret. With `.in_window = true` the box is measured from the window's top-left corner instead, as for a menu at the pointer.
- It is drawn after the tree and hit first, and scroll regions around it do not cut it.
- `cx.on_dismiss` is sent when a press lands outside the popup, or on Escape for the top one. The press only closes it, as with the OS's menus: the element under it gets no pointer event and no click, so pressing the button that opened a popup closes it.

## Menus

`cx.set_menu_bar` gives the app its menu bar, and `cx.show_menu` opens a context menu at a point in the window, or where the pointer is when it gets none. Items send their message like a click.

```c3
fn void Main.context_menu(&self, Cx* cx) {
	cx.show_menu({ { .label = "Copy", .on = cx.handler(&Main.copy) } });
}

fn void Main.render(&self, Cx* cx) {
	MenuItem[] edit = {
		{ .label = "Undo", .keys = "primary+z", .on = cx.handler(&Main.undo) },
		{ }, // a separator
		{ .label = "Copy", .keys = "primary+c", .on = cx.handler(&Main.copy) },
	};
	cx.set_menu_bar({ { .label = "Edit", .items = edit } });
	cx.@div({ .flex = COLUMN, .grow = 1 }, cx.on_right_click(&Main.context_menu)) {
		cx.view(self.bar); // an entity of kit::menu_bar(): draws the bar where the OS has none
		cx.view(self.content);
	};
}
```

- `set_menu_bar` may run every frame: the App copies the menus only when they changed.
- `app.draw_context_menus()` has the kit's `MenuBar` draw context menus on macOS and Windows too, in the app's own look and theme, instead of the OS's menus; the menu bar stays the OS's.
- On macOS and Windows the menus are the OS's own; on Linux the kit's `MenuBar` draws them, and draws nothing where the OS shows them.
- An item's `keys` is a chord in the keymap's form; the App runs the item when the chord is pressed and no element took the key (a key handler that does not take a key calls `cx.propagate()`). A disabled item takes no key. This holds on macOS too, so a focused text field or editor gets Cmd+C, Cmd+V or Cmd+Z before an Edit menu that binds them; only the application menu's own items (Quit, Hide) go to the OS first.
- An item with neither label nor submenu is a separator; `disabled` greys it out, and `checked` puts a check mark before it. `icon` puts an `Icon` before it in menus qbui draws (the kit's menu bar and context menus), where a check mark takes its place; native menus show no icons.
- An item with `items` is a submenu; the kit's `MenuBar` opens it beside the item when the pointer rests on it or it is clicked, up to `SUBMENU_DEPTH` (4) levels.
- In menus the kit draws, Up and Down move through the open menu's items (separators and disabled items are skipped), Right opens the highlighted submenu or the next menu of the bar, Left closes a submenu or goes to the menu before, and Enter or Space chooses; opening a menu, or a context menu, gives it the keys.

## Event handlers

Handlers are arguments of an element macro, after its style: `@div`, `box`, `text` and `image` take any number of them (see [Handlers](entities.md#handlers) for the three forms a handler takes). An element without a style of its own passes `{ }`. `textf` takes none; put it in a `@div` that has them.

| Macro | When it runs |
|---|---|
| `cx.on_click(...)` | The element was pressed and released with the left button, the pointer still over it |
| `cx.on_right_click(...)` | The same with the right button |
| `cx.on_middle_click(...)` | The same with the middle button (the wheel) |
| `cx.on_double_click(...)` | On the second click of a double click; the first click still runs `on_click` |
| `cx.on_enter(...)` | The pointer is now over the element or one of its children, because it moved or the element did |
| `cx.on_leave(...)` | The pointer is no longer over the element and its children, also when the element left the tree |
| `cx.on_hover(method[, arg])` | Both: the method gets `true` on entering and `false` on leaving |
| `cx.on_pointer_down`, `on_pointer_move`, `on_pointer_up`, `on_pointer` (all three) | Raw pointer events, with the position (see [Input](input.md#raw-pointer-events)) |
| `cx.on_scroll(method[, arg])` | The wheel over the element (see [Input](input.md#the-wheel)) |
| `cx.on_focus(...)`, `cx.on_blur(...)` | The element takes or loses the focus (see [Input](input.md#focus)) |
| `cx.on_key(chord, ...)`, `on_key_down`, `on_key_up`, `on_text` | Keys and text while the element or one inside it has the focus (see [Input](input.md#keyboard)) |
| `cx.drag(value)`, `cx.on_drop(method[, arg])` | The element can be dragged carrying `value`; a dragged value or files are dropped on it (see [Input](input.md#drag-and-drop)) |

```c3
cx.@div(ROW, cx.on_click(&List.select, i), cx.on_double_click(&List.open, i), cx.on_enter(&List.preview, i)) {
	cx.text(item.name);
};
cx.text("Open", LINK, cx.on_click(&Doc.open));
```

- An `on_*` call on a line of its own is a compile error (its result must be kept): handlers no longer go in the body.

- A click goes to the innermost element under the pointer that has a handler for that button.
- A render between the press and the release keeps the click, as long as the element is made on the same line and in the same place.
- Give a clickable element `pressed` colors to show while it is held down (see [Styles](style.md#hover-and-pressed)).
- The handlers that get an event (`on_hover`, the pointer ones, `on_scroll`, `on_key_down`, `on_key_up`, `on_text`) take a method of the rendering entity, or of another entity with its handle first (see [Input](input.md)), which gets the event as its last parameter.
