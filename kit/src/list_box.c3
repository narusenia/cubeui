// A list box in the kit's look.
module qbui::kit;
import qbui, qbui::kit::headless, std::math;

<* See `kit::headless::ListBox`. *>
alias ListBox = headless::ListBox;

<* A list box of copies of `items`, in the kit's look. Free it with the entity. *>
fn ListBox list_box(String[] items, usz selected = 0, float width = 0, float height = 160, Allocator allocator = mem) {
	ListBox x = headless::list_box(items, selected, width, height, allocator);
	x.skin = &list_box_skin;
	return x;
}

<* The kit's look of a list box. *>
fn void list_box_skin(ListBox* self, Cx* cx) {
	Theme* t = cx.theme();
	Style style = {
		.rounded = t.radius.md,
		.bg = t.surface,
		.border = 1,
		.border_color = t.border,
		.focused = { .border_color = t.focus },
	};
	headless::@list_box(cx, self, style, math::round(t.font_size.md * 2) ; sz row) {
		bool selected = (usz)row == self.selected;
		Style item = {
			.align = CENTER,
			.px = t.space * 2,
			.bg = selected ? t.selection : { },
			.hover = { .bg = selected ? t.selection : t.hover },
		};
		headless::@list_row(cx, self, item, (usz)row) {
			cx.text(self.items[row], { .color = t.text, .ellipsis = true, .grow = 1 });
		};
	};
}
