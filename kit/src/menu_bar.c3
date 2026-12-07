// The menus the kit draws, in its look.
module qbui::kit;
import qbui, qbui::kit::headless;

<* The menus the kit draws where the OS has none; see `kit::headless::MenuBar`. *>
alias MenuBar = headless::MenuBar;

<* An item of an open menu; see `kit::headless::SubmenuAt`. *>
alias SubmenuAt = headless::SubmenuAt;

<* How many submenus deep the kit's menus open. *>
const int SUBMENU_DEPTH = headless::SUBMENU_DEPTH;

<* A menu bar to create as an entity, in the kit's look. *>
fn MenuBar menu_bar() => { .skin = &menu_bar_skin };

<* The kit's look of the menus: a bar of titles on the surface color, and menus in raised boxes. *>
fn void menu_bar_skin(MenuBar* self, Cx* cx) {
	Theme* t = cx.theme();
	Menus* m = &cx.app.menus;
	bool bar = m.support == NONE && m.bar.len;
	if (!bar && !m.context_open) {
		cx.box(); // nothing to draw: the OS shows the menus, or there are none
		return;
	}

	cx.@div({ .flex = ROW, .bg = bar ? t.surface : { }, .px = t.space, .border_color = t.border }) {
		if (bar) {
			foreach (i, &menu : m.bar) {
				Style title = { .px = t.space, .py = t.space / 2, .rounded = t.radius.md, .hover = { .bg = t.hover } };
				headless::@menu_title(cx, self, title, (int)i ; bool open) {
					cx.text(menu.label, { .nowrap = true });
					if (open) {
						headless::@menu_popup(cx, { .side = BELOW, .gap = 2 }, { }) {
							draw_items(self, cx, m, menu.items, 0);
						};
					}
				};
			}
		}
		if (m.context_open) {
			headless::@menu_popup(cx, { .x = m.context_x, .y = m.context_y, .w = 1, .h = 1, .in_window = true }, { }) {
				draw_items(self, cx, m, m.context, 0);
			};
		}
	};
}

// The items of one open menu, `depth` submenus down, as a column in a raised box.
fn void draw_items(MenuBar* self, Cx* cx, Menus* m, MenuItem[] items, int depth) @private {
	Theme* t = cx.theme();
	cx.@div(
		{
			.flex = COLUMN,
			.bg = t.popover,
			.border = 1,
			.border_color = t.border,
			.rounded = t.radius.md,
			.p = t.space,
			.min_w = 180,
			.shadow = t.shadow,
		}
	) {
		bool marks = false; // room for check marks or icons when any item has one, so the labels line up
		foreach (&item : items) if (item.checked || !item.icon.is_empty()) marks = true;
		foreach (i, &item : items) {
			if (!item.label.len && !item.items.len) {
				cx.box({ .h = 1, .my = t.space, .bg = t.border });
				continue;
			}
			Color color = item.disabled ? t.muted : t.text;
			Style row = {
				.flex = ROW,
				.align = CENTER,
				.gap = t.space * 2,
				.px = t.space * 2,
				.py = t.space * 1.5f,
				.rounded = t.radius.sm,
			};
			if (!item.disabled) row.hover = { .bg = t.hover };
			headless::@menu_item(cx, self, row, item, depth, (int)i ; bool open) {
				if (item.checked) {
					cx.icon(IconName.CHECK, { .w = 12, .color = color });
				} else if (!item.icon.is_empty()) {
					cx.icon(item.icon, { .w = 12, .color = item.disabled ? color : t.muted });
				} else if (marks) {
					cx.box({ .w = 12 });
				}
				cx.textf(
					"%s%s",
					item.label,
					item.items.len ? " ›" : "",
					style: { .color = color, .nowrap = true, .grow = 1 }
				);
				if (item.keys.len) cx.text(
					item.keys,
					{ .ml = t.space * 4, .color = t.muted, .font_size = t.font_size.sm, .nowrap = true }
				);
				if (open) {
					cx.@popup({ .side = RIGHT, .gap = 2 }, { }) {
						draw_items(self, cx, m, item.items, depth + 1);
					};
				}
			};
		}
	};
}
