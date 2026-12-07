// A list box: an entity holding a list of lines with one selected, which scrolls and renders only the rows in view.
module qbui::kit;
import qbui, qbui::entity, std::math;

<*
 Lines with one selected, chosen by a click or with Up, Down, Home and End while it has the focus; the selection
 stays in view. Make one with `list_box`, create it as an entity, place it with `cx.view(handle)` and read `selected`
 in render.
*>
struct ListBox {
	Allocator allocator;
	String[] items; // copies, owned
	usz selected;
	Scroll scroll;
	float width, height; // 0 = as the parent allows
	Kept changed; // sent when the user selects another item; see `kit::on_change`
}

<* A list box of copies of `items`. Free it with the entity. *>
fn ListBox list_box(String[] items, usz selected = 0, float width = 0, float height = 160, Allocator allocator = mem) {
	return {
		.allocator = allocator,
		.items = copies_of(allocator, items),
		.selected = selected,
		.width = width,
		.height = height
	};
}

<* Free the copies of the items. *>
fn void ListBox.free(&self) {
	foreach (item : self.items) item.free(self.allocator);
	alloc::free(self.allocator, self.items.ptr);
	self.changed.free();
}

fn float row_height(Cx* cx) @private => math::round(cx.theme().font_size.md * 2);

<* Show copies of `items` in place of the ones it has, with the one at `selected` selected; sends no change. *>
fn void ListBox.set_items(&self, String[] items, usz selected = 0) {
	foreach (item : self.items) item.free(self.allocator);
	alloc::free(self.allocator, self.items.ptr);
	self.items = copies_of(self.allocator, items);
	self.selected = items.len ? math::min(selected, (usz)items.len - 1) : 0;
	self.scroll = { };
}

<* Select the item at `index`, scrolled into view. *>
fn void ListBox.choose(&self, Cx* cx, usz index) {
	if (!self.items.len) return;
	usz before = self.selected;
	self.selected = math::min(index, (usz)self.items.len - 1);
	if (self.selected != before) cx.send(self.changed);
	float h = row_height(cx);
	self.scroll.reveal(0, self.selected * h, 1, h);
}

<* Move the selection by `by` items, stopping at the ends. *>
fn void ListBox.step(&self, Cx* cx, int by) {
	self.choose(cx, (usz)math::clamp((long)self.selected + by, 0, (long)self.items.len - 1));
}

<* Select the first item (`to_end` false) or the last. *>
fn void ListBox.to_end(&self, Cx* cx, bool to_end) => self.choose(cx, to_end ? (usz)self.items.len - 1 : 0);

fn void ListBox.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	float h = row_height(cx);
	Style style = {
		.w = self.width,
		.h = self.height,
		.grow = self.width ? 0 : 1,
		.rounded = t.radius.md,
		.bg = t.surface,
		.border = 1,
		.border_color = t.border,
		.focused = { .border_color = t.focus },
		.focusable = true,
	};
	cx.@uniform_list(
		&self.scroll,
		self.items.len,
		h,
		style,
		cx.on_key("up", &ListBox.step, -1),
		cx.on_key("down", &ListBox.step, 1),
		cx.on_key("home", &ListBox.to_end, false),
		cx.on_key("end", &ListBox.to_end, true) ; sz row
	) {
		bool selected = (usz)row == self.selected;
		cx.@div(
			{
				.h = h,
				.grow = 1,
				.align = CENTER,
				.px = t.space * 2,
				.bg = selected ? t.selection : { },
				.hover = { .bg = selected ? t.selection : t.hover },
			},
			cx.on_click(&ListBox.choose, (usz)row)
		) {
			cx.text(self.items[row], { .color = t.text, .ellipsis = true, .grow = 1 });
		};
	};
}
