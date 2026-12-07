// A list box in the kit's look.
module qbui::kit;
import qbui, qbui::kit::headless, std::math;

<* See `kit::headless::ListBox`. *>
alias ListBox = headless::ListBox;

<* How a list box renders in the app's own look; see `kit::headless::ListBoxSkin`. *>
alias ListBoxSkin = headless::ListBoxSkin;

<* How the kit's skin draws a list box; see `kit::headless::ListBoxLook`. *>
alias ListBoxLook = headless::ListBoxLook;

<* Makes a list box's look from the theme, on each render. *>
alias ListBoxLookOf = headless::ListBoxLookOf;

<* A list box of copies of `items`, and of `icons` before them if given, in the kit's look. Free it with the entity. *>
fn ListBox list_box(
	String[] items,
	usz selected = 0,
	float width = 0,
	float height = 160,
	Icon[] icons = { },
	Allocator allocator = mem
) {
	ListBox x = headless::list_box(items, selected, width, height, icons, allocator);
	x.skin = &list_box_skin;
	return x;
}

<*
 The kit's look of a list box: a rounded box on the surface color with a border that takes the focus color, rows twice
 the medium font size tall, and the selected row on the selection color.
*>
fn ListBoxLook list_box_look(Theme* t) {
	Style row = {
		.flex = ROW,
		.align = CENTER,
		.gap = t.space * 1.5f,
		.px = t.space * 2,
		.hover = { .bg = t.hover },
	};
	Style selected_row = row;
	selected_row.bg = t.selection;
	selected_row.hover = { .bg = t.selection };
	return {
		.box = {
			.rounded = t.radius.md,
			.bg = t.surface,
			.border = 1,
			.border_color = t.border,
			.focused = { .border_color = t.focus },
		},
		.row_height = math::round(t.font_size.md * 2),
		.row = row,
		.selected_row = selected_row,
		.icon = { .w = t.font_size.md, .color = t.muted },
		.text = { .color = t.text, .ellipsis = true, .grow = 1 },
	};
}

<* Draws a list box in its `look_of`, or in `list_box_look` of the theme. *>
fn void list_box_skin(ListBox* self, Cx* cx) {
	Theme* t = cx.theme();
	ListBoxLook look = self.look_of ? self.look_of(t) : list_box_look(t);
	float row_height = look.row_height ?: math::round(t.font_size.md * 2);
	headless::@list_box(cx, self, look.box, row_height ; sz row) {
		headless::@list_row(cx, self, (usz)row == self.selected ? look.selected_row : look.row, (usz)row) {
			Icon icon = self.icon_at((usz)row);
			if (!icon.is_empty()) cx.icon(icon, look.icon);
			cx.text(self.items[row], look.text);
		};
	};
}
