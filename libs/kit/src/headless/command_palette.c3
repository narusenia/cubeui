// A command palette: a search field over a list of items that narrows as the user types, as for commands or files;
// its look is its skin's.
module qbui::kit::headless;
import qbui, qbui::entity, std::collections::list, std::math;

<* Default width of the command palette panel, in logical pixels. *>
const float PALETTE_WIDTH = 540;

<* Default maximum height of the command palette results list, in logical pixels. *>
const float PALETTE_MAX_HEIGHT = 340;

<* Default height of one result row in the command palette, in logical pixels. *>
const float PALETTE_ROW_HEIGHT = 30;

<* Default distance from the top edge of the window to the palette panel, in logical pixels. *>
const float PALETTE_TOP_OFFSET = 56;

<* Default font size for palette item labels, in logical pixels. *>
const float PALETTE_FONT_SIZE = 13;

<*
 How a command palette is laid out, and how the styled kit's skin draws it: its sizes, where zero fields use the
 defaults above, and styles of its parts. The skin sizes the parts from the sizes. Make one with
 the styled kit's `command_palette_look` and change the fields that differ.
*>
struct CommandPaletteLook {
	float width; // of the panel
	float max_height; // of the list, which scrolls past it
	float row_height; // of an item's row
	float top_offset; // from the window's top edge to the panel
	float font_size; // of an item's label
	Style scrim; // over the window, a column that holds the panel `top_offset` from its top
	Style panel; // `width` wide, a column of the header, the rule and the list
	Style header; // the row of the search icon and the field
	Style search_icon; // the icon before the field
	Icon search;
	Style field; // the row that holds the search field
	Style rule; // the line under the header; zero height = none
	Style list; // the items, which scroll under its `scroll_bar`
	Style row; // an item's row, a row of its label and its shortcut
	Style highlighted_row; // the row Enter chooses; a disabled item's row loses its `hover` and `cursor`
	Style item; // the row of an item's icon, label and detail
	Style icon; // an item's icon; zero width = `font_size`
	Style label; // an item's label; zero font size = `font_size`
	Style disabled_label; // a disabled item's label; zero font size = `font_size`
	Color matched; // the characters of a label that match the query
	Style detail; // the text after an item's label
	Style key; // the key cap of an item's shortcut
	Style key_text; // the text in it
	Style empty; // the row of the line shown when nothing matches, 1.4 rows tall
	Style empty_text; // that line
}

<* Makes a command palette's look from the theme, on each render. *>
alias CommandPaletteLookOf = fn CommandPaletteLook(Theme* theme);

<* One selectable entry in a CommandPalette. *>
struct PaletteItem {
	String label; // primary display text
	String detail; // optional muted secondary text (e.g. parent directory)
	String shortcut; // optional right-aligned shortcut chord (e.g. "primary+s")
	String search_text; // optional text matched against the query; defaults to `label`
	bool disabled; // rendered muted and cannot be confirmed
	Icon icon; // before the label, such as the styled kit's `file_icon(name)` for a file; zero = none
}

<*
 A modal picker: shows a search input above a virtualized, keyboard-navigable filtered list.
 Opens with `open_items`, closes on Escape / backdrop click (sending `dismissed`) or Enter / row click (setting `chosen`
 and sending `changed`, wired via the styled kit's `on_change`). It draws what its `skin` draws, with `@palette`,
 `@palette_list` and `@palette_row`.
*>
struct CommandPalette {
	entity::Handle{TextField} input;
	bool open;
	String empty_message; // heap string shown when no items match
	List{PaletteItem} items; // owned deep copies of the active item list
	List{FuzzyRank} filtered; // indices into `items` matching the current query
	sz highlighted; // index into `filtered`, or -1 when `filtered` is empty
	sz chosen; // index into `items` of the last confirmed item, or -1
	ulong last_revision; // last `input.revision` reflected in `filtered`
	Scroll scroll;
	bool revealing; // scroll `highlighted` into view on the next render
	CommandPaletteLook look; // its sizes lay the list out; the styled kit's skin sets it from `look_of` on each render
	CommandPaletteSkin skin; // renders it while it is open; null = nothing
	// the look the styled kit's skin draws in, made on each render; null = `kit::command_palette_look` with the sizes of
	// `look`
	CommandPaletteLookOf look_of;
	Kept changed; // sent when an item is confirmed; read `chosen` in the handler
	Kept dismissed; // sent when cancelled via Escape or clicking the backdrop
}

<*
 Send the message of `on` (from `cx.on_click` or `cx.handler`) when the palette is dismissed without choosing an item:
 Escape or a click on the backdrop. Call it in the render that places the palette, beside `on_change`.
*>
fn void entity::Handle{CommandPalette}.on_dismiss(self, Cx* cx, On on) => cx.keep(&self.peek(cx)!!.dismissed, on);

<*
 Send the message of `on` (from `cx.on_click` or `cx.handler`) when an item is confirmed; read `chosen` in the handler.
 Call it in the render that places the
 component: `self.command_palette.on_change(cx, cx.handler(&Main.command_palette_changed));`. Values set from code send
 nothing.
*>
fn void entity::Handle{CommandPalette}.on_change(self, Cx* cx, On on) => cx.keep(&self.peek(cx)!!.changed, on);

<* How a command palette renders while it is open: `kit::headless::@palette` holding its search field and list. *>
alias CommandPaletteSkin = fn void(CommandPalette* self, Cx* cx);

<*
 Create a closed CommandPalette, without a skin, with its search field created in `app` in the theme's look of a text
 field. Free with the entity or `free`.
*>
fn CommandPalette command_palette(App* app, CommandPaletteLook look = { }) {
	CommandPalette pal = {
		.input = entity::create(app, text_field("", "")),
		.highlighted = -1,
		.chosen = -1,
		.look = look,
	};
	pal.items.init(mem);
	pal.filtered.init(mem);
	return pal;
}

<* Free all owned items, strings and listeners of the palette. *>
fn void CommandPalette.free(&self) {
	free_palette_items(&self.items);
	self.items.free();
	self.filtered.free();
	if (self.empty_message.ptr) self.empty_message.free(mem);
	self.changed.free();
	self.dismissed.free();
}

<* Deprecated: use `handle.on_dismiss(cx, on)`. *>
fn void on_palette_dismiss(
	Cx* cx,
	entity::Handle{CommandPalette} handle,
	On on
) @deprecated("use handle.on_dismiss(cx, on)") => handle.on_dismiss(cx, on);

<*
 Open the palette with deep copies of `items`, clear the query, focus its search input, and select the first enabled
 entry.
*>
fn void CommandPalette.open_items(
	&self,
	Cx* cx,
	PaletteItem[] items,
	String placeholder = "Type to search…",
	String empty_message = "No matching items"
) {
	free_palette_items(&self.items);
	foreach (item : items) {
		self.items.push(
			{
				.label = copy_non_empty(item.label),
				.detail = copy_non_empty(item.detail),
				.shortcut = copy_non_empty(item.shortcut),
				.search_text = copy_non_empty(item.search_text),
				.icon = item.icon,
				.disabled = item.disabled,
			}
		);
	}
	replace_palette_string(&self.empty_message, empty_message);
	self.open = true;
	self.chosen = -1;
	self.scroll = { };
	self.revealing = false;

	self.input.@change(cx ; TextField* tf) {
		tf.set_text("");
		if (tf.placeholder.ptr) tf.placeholder.free(tf.allocator);
		tf.placeholder = placeholder.copy(tf.allocator);
		self.last_revision = tf.revision;
	};
	refilter_palette(self, "");
	cx.focus(self.input);
}

<* Close the palette without sending `changed` or `dismissed`. *>
fn void CommandPalette.close(&self) {
	self.open = false;
	self.revealing = false;
}

<* Dismiss the palette as if Escape or the backdrop was pressed, sending `dismissed`. *>
fn void CommandPalette.dismiss(&self, Cx* cx) {
	if (!self.open) return cx.skip_render();
	self.open = false;
	self.revealing = false;
	cx.send(self.dismissed);
}

<* Move the highlight by `by` rows, wrapping around and skipping disabled items when enabled ones exist. *>
fn void CommandPalette.step(&self, Cx* cx, int by) {
	if (!self.open) return cx.skip_render();
	sync_query(self, cx);
	sz count = self.filtered.len();
	if (!count) return cx.skip_render();
	int dir = by >= 0 ? 1 : -1;
	sz steps = (sz)(by >= 0 ? by : -by);
	sz cur = self.highlighted >= 0 && self.highlighted < count ? self.highlighted : (dir > 0 ? count - 1 : 0);
	for (sz s = 0; s < steps; s++) {
		cur = next_row(self, cur, dir);
	}
	self.highlighted = cur;
	self.revealing = true;
}

<* Move the highlight by one page of visible rows, clamping at the ends. *>
fn void CommandPalette.page(&self, Cx* cx, int dir) {
	if (!self.open) return cx.skip_render();
	sync_query(self, cx);
	sz count = self.filtered.len();
	if (!count) return cx.skip_render();
	float row_h = self.look.row_height ?: PALETTE_ROW_HEIGHT;
	float max_h = self.look.max_height ?: PALETTE_MAX_HEIGHT;
	sz jump = math::max((sz)1, (sz)(max_h / row_h) - 1);
	sz cur = self.highlighted >= 0 ? self.highlighted : 0;
	sz target = math::clamp(cur + (sz)dir * jump, (sz)0, count - 1);
	self.highlighted = nearest_enabled(self, target, dir >= 0 ? 1 : -1);
	self.revealing = true;
}

<* Confirm the currently highlighted item if enabled, closing the palette and sending `changed`. *>
fn void CommandPalette.confirm(&self, Cx* cx) {
	if (!self.open) return cx.skip_render();
	sync_query(self, cx);
	if (self.highlighted < 0 || self.highlighted >= self.filtered.len()) return cx.skip_render();
	sz item_idx = self.filtered[self.highlighted].index;
	if (self.items[item_idx].disabled) return cx.skip_render();
	self.chosen = item_idx;
	self.open = false;
	self.revealing = false;
	cx.send(self.changed);
}

<* Deprecated: use `choose`. *>
fn void CommandPalette.choose_row(&self, Cx* cx, usz row_index) @deprecated("use choose") => self.choose(cx, row_index);

<* Confirm the filtered row at `row_index`, as a click on it does, if it is enabled. *>
fn void CommandPalette.choose(&self, Cx* cx, usz row_index) {
	if (!self.open) return cx.skip_render();
	sync_query(self, cx);
	if (row_index >= (usz)self.filtered.len()) return cx.skip_render();
	sz item_idx = self.filtered[(sz)row_index].index;
	if (self.items[item_idx].disabled) {
		cx.focus(self.input);
		return cx.skip_render();
	}
	self.highlighted = (sz)row_index;
	self.chosen = item_idx;
	self.open = false;
	self.revealing = false;
	cx.send(self.changed);
}

<* Keep keyboard focus on the search input when clicking non-interactive chrome inside the palette card. *>
fn void CommandPalette.focus_input(&self, Cx* cx) {
	if (self.open) cx.focus(self.input);
	cx.skip_render();
}

<*
 The query typed in the palette's search field: what `filtered` matched, and what a skin highlights in the labels.
*>
fn String CommandPalette.query(&self, Cx* cx) => self.input.get(cx)!!.text();

fn void CommandPalette.render(&self, Cx* cx) {
	if (!self.open) {
		cx.box();
		return;
	}
	sync_query(self, cx);
	if (self.skin) return self.skin(self, cx);
	cx.box();
}

<*
 The palette of a skin, while it is `open`: a scrim with `scrim` over the whole window, holding a panel with `panel`
 that the body fills, such as with the search field (`cx.view(palette.input)`) and `@palette_list`. A press on the
 scrim or Escape dismisses it; in the panel, Up and Down (or Ctrl+P and Ctrl+N), Page Up and Page Down move the
 highlight and Enter chooses, and a press on its parts that take no focus gives the focus back to the search field.
*>
macro void @palette(Cx* cx, CommandPalette* palette, Style scrim, Style panel; @body()) {
	@modal(cx, cx.on_click(&CommandPalette.dismiss), { .flex = COLUMN }) {
		cx.@div(scrim, cx.on_click(&CommandPalette.dismiss)) {
			cx.@div(
				panel,
				cx.on_click(&CommandPalette.focus_input),
				cx.on_key("down", &CommandPalette.step, 1),
				cx.on_key("up", &CommandPalette.step, -1),
				cx.on_key("ctrl+n", &CommandPalette.step, 1),
				cx.on_key("ctrl+p", &CommandPalette.step, -1),
				cx.on_key("pagedown", &CommandPalette.page, 1),
				cx.on_key("pageup", &CommandPalette.page, -1),
				cx.on_key("enter", &CommandPalette.confirm)
			) {
				@body();
			};
		};
	};
}

<*
 The list of the items that match the query, with `style`: rows of the look's `row_height`, of which only those in
 view render, at most its `max_height` tall with the vertical padding of `style`, keeping the highlighted row in view;
 the body renders the row at its index, with `@palette_row`. Show something else when `filtered` is empty.
*>
macro void @palette_list(Cx* cx, CommandPalette* palette, Style style; @body(sz row)) {
	sz count = palette.filtered.len();
	float row_h = palette.look.row_height ?: PALETTE_ROW_HEIGHT;
	float pad = style.layout().padding.top;
	float content_h = (float)count * row_h + pad + style.layout().padding.bottom;
	float list_h = math::min(content_h, palette.look.max_height ?: PALETTE_MAX_HEIGHT);
	if (palette.revealing && palette.highlighted >= 0) {
		if (!palette.scroll.view_h) palette.scroll.view_h = list_h;
		palette.scroll.reveal(0, pad + (float)palette.highlighted * row_h, 1, row_h);
		palette.revealing = false;
	}
	style.h = list_h;
	cx.@uniform_list(&palette.scroll, count, row_h, style ; sz row) {
		@body(row);
	};
}

<*
 The row at `row` of the palette's list, with `style`, as tall as its rows; the body gets its item and whether it is
 highlighted, where Enter chooses (a disabled item never is). A click chooses an item that is not disabled.
*>
macro void @palette_row(
	Cx* cx,
	CommandPalette* palette,
	Style style,
	sz row; @body(PaletteItem* item, bool highlighted)
) {
	PaletteItem* item = &palette.items[palette.filtered[row].index];
	style.h = palette.look.row_height ?: PALETTE_ROW_HEIGHT;
	cx.@div(style, cx.on_click(&CommandPalette.choose, (usz)row)) {
		@body(item, row == palette.highlighted && !item.disabled);
	};
}

fn void sync_query(CommandPalette* self, Cx* cx) @private {
	TextField* tf = self.input.get(cx)!!;
	if (tf.revision == self.last_revision) return;
	self.last_revision = tf.revision;
	refilter_palette(self, tf.text());
}

fn void refilter_palette(CommandPalette* self, String query) @private {
	@pool() {
		String[] candidates = mem::temp_array(String, self.items.len());
		foreach (i, &item : self.items) {
			candidates[i] = item.search_text.len ? item.search_text : item.label;
		}
		fuzzy_rank(query, candidates, &self.filtered);
	};
	self.scroll = { };
	self.revealing = false;
	if (!self.filtered.len()) {
		self.highlighted = -1;
		return;
	}
	self.highlighted = nearest_enabled(self, 0, 1);
}

fn sz next_row(CommandPalette* self, sz start, int dir) @private {
	sz count = self.filtered.len();
	for (sz step = 1; step <= count; step++) {
		sz idx = (start + (sz)dir * step + count * 2) % count;
		if (!self.items[self.filtered[idx].index].disabled) return idx;
	}
	return (start + (sz)dir + count) % count;
}

fn sz nearest_enabled(CommandPalette* self, sz start, int dir) @private {
	sz count = self.filtered.len();
	if (!self.items[self.filtered[start].index].disabled) return start;
	for (sz step = 1; step < count; step++) {
		sz idx = (start + (sz)dir * step + count * 2) % count;
		if (!self.items[self.filtered[idx].index].disabled) return idx;
	}
	return start;
}

fn String copy_non_empty(String s) @private => s.len ? s.copy(mem) : (String) { };

fn void replace_palette_string(String* dst, String src) @private {
	if (dst.ptr == src.ptr && dst.len == src.len) return;
	String copy = copy_non_empty(src);
	if (dst.ptr) dst.free(mem);
	*dst = copy;
}

fn void free_palette_items(List{PaletteItem}* items) @private {
	foreach (&item : *items) {
		if (item.label.ptr) item.label.free(mem);
		if (item.detail.ptr) item.detail.free(mem);
		if (item.shortcut.ptr) item.shortcut.free(mem);
		if (item.search_text.ptr) item.search_text.free(mem);
	}
	items.clear();
}
