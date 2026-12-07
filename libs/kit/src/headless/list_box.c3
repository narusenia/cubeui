// A list box: an entity holding lines with one selected, which scrolls and renders only the rows in view; its look is
// its skin's.
module qbui::kit::headless;
import qbui, qbui::entity, std::math;

<*
 Lines with one selected, chosen by a click or with Up, Down, Home and End while it has the focus; the selection
 stays in view. Make one with `list_box`, create it as an entity, place it with `cx.view(handle)` and read `selected`
 in render.
*>
struct ListBox {
	Allocator allocator;
	String[] items; // copies, owned
	Icon[] icons; // an icon before each item, copied and owned; empty = none
	usz selected;
	Scroll scroll;
	float width, height; // 0 = as the parent allows
	float row_height; // of every row, as the last render laid them out; 0 = the kit's
	ListBoxSkin skin; // renders it; null = nothing
	Kept changed; // sent when the user selects another item; see `on_change`
	ListBoxLookOf look_of; // the look the styled kit's skin draws in, made on each render; null = `kit::list_box_look`
}

<*
 Send the message of `on` (from `cx.on_click` or `cx.handler`) when the user selects another item. Call it in the render
 that places the
 component: `self.list_box.on_change(cx, cx.handler(&Main.list_box_changed));`. Values set from code send nothing.
*>
fn void entity::Handle{ListBox}.on_change(self, Cx* cx, On on) => cx.keep(&self.peek(cx)!!.changed, on);

<*
 How the styled kit's skin draws a list box: styles of its parts and the height of its rows. Make one with
 the styled kit's `list_box_look` and change the fields that differ.
*>
struct ListBoxLook {
	Style box; // the list; its size is the list box's `width` and `height`
	float row_height; // of every row; 0 = the theme's medium font size twice
	Style row; // a row, a row of its icon and text
	Style selected_row; // the selected row
	Style icon; // an item's icon
	Style text; // an item's text
}

<* Makes a list box's look from the theme, on each render. *>
alias ListBoxLookOf = fn ListBoxLook(Theme* theme);

<* A list box of copies of `items`, and of `icons`, one before each item, if given. Free it with the entity. *>
fn ListBox list_box(
	String[] items,
	usz selected = 0,
	float width = 0,
	float height = 160,
	Icon[] icons = { },
	Allocator allocator = mem
) {
	return {
		.allocator = allocator,
		.items = copies_of(allocator, items),
		.icons = icon_copies(allocator, icons),
		.selected = selected,
		.width = width,
		.height = height
	};
}

<* The icon before the item at `index`; the zero Icon when it has none. *>
fn Icon ListBox.icon_at(&self, usz index) => index < self.icons.len ? self.icons[index] : { };

<* Free the copies of the items. *>
fn void ListBox.free(&self) {
	foreach (item : self.items) item.free(self.allocator);
	alloc::free(self.allocator, self.items.ptr);
	if (self.icons.len) alloc::free(self.allocator, self.icons.ptr);
	self.changed.free();
}

<* How a list box renders in the app's own look: `kit::headless::@list_box` holding an `@list_row` for each row. *>
alias ListBoxSkin = fn void(ListBox* self, Cx* cx);

fn float row_height(ListBox* self, Cx* cx) @private => self.row_height ?: math::round(cx.theme().font_size.md * 2);

<*
 Show copies of `items` and `icons` in place of the ones it has, with the one at `selected` selected; sends no change.
*>
fn void ListBox.set_items(&self, String[] items, usz selected = 0, Icon[] icons = { }) {
	foreach (item : self.items) item.free(self.allocator);
	alloc::free(self.allocator, self.items.ptr);
	if (self.icons.len) alloc::free(self.allocator, self.icons.ptr);
	self.items = copies_of(self.allocator, items);
	self.icons = icon_copies(self.allocator, icons);
	self.selected = items.len ? math::min(selected, (usz)items.len - 1) : 0;
	self.scroll = { };
}

<* Select the item at `index`, scrolled into view. *>
fn void ListBox.choose(&self, Cx* cx, usz index) {
	if (!self.items.len) return;
	usz before = self.selected;
	self.selected = math::min(index, (usz)self.items.len - 1);
	if (self.selected != before) cx.send(self.changed);
	float h = row_height(self, cx);
	self.scroll.reveal(0, self.selected * h, 1, h);
}

<* Move the selection by `by` items, stopping at the ends. *>
fn void ListBox.step(&self, Cx* cx, int by) {
	self.choose(cx, (usz)math::clamp((long)self.selected + by, 0, (long)self.items.len - 1));
}

<* Select the first item (`to_end` false) or the last, as Home and End do; the same as a slider's `to_bound`. *>
fn void ListBox.to_bound(&self, Cx* cx, bool to_end) => self.choose(cx, to_end ? (usz)self.items.len - 1 : 0);

<* Deprecated: use `to_bound`. *>
fn void ListBox.to_end(&self, Cx* cx, bool to_end) @deprecated("use to_bound") => self.to_bound(cx, to_end);

fn void ListBox.render(&self, Cx* cx) {
	if (self.skin) return self.skin(self, cx);
	cx.box();
}

<*
 The list of a list box's skin, with `style`: rows `row_height` logical pixels tall, of which only those in view
 render; the body renders the row at its index, with `@list_row`. It takes the focus, and Up, Down, Home and End move
 the selection, kept in view. Its size is the list box's `width` and `height` (0: as the parent allows).
*>
macro void @list_box(Cx* cx, ListBox* list, Style style, float row_height; @body(sz row)) {
	list.row_height = row_height;
	style.w = list.width;
	style.h = list.height;
	style.grow = list.width ? 0 : 1;
	style.focusable = true;
	cx.@uniform_list(
		&list.scroll,
		list.items.len,
		row_height,
		style,
		cx.on_key("up", &ListBox.step, -1),
		cx.on_key("down", &ListBox.step, 1),
		cx.on_key("home", &ListBox.to_bound, false),
		cx.on_key("end", &ListBox.to_bound, true) ; sz row
	) {
		@body(row);
	};
}

<* The row at `index` of a list box, with `style`, as tall as its rows; a click selects it. *>
macro void @list_row(Cx* cx, ListBox* list, Style style, usz index; @body()) {
	style.h = list.row_height;
	style.grow = 1;
	cx.@div(style, cx.on_click(&ListBox.choose, index)) {
		@body();
	};
}
