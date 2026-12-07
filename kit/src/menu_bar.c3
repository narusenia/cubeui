// Menus drawn in the window, where the OS has none: the menu bar and context menus of `cx.set_menu_bar` and `cx.show_menu`.
module qbui::kit;
import qbui;

<*
 The menus the App's platform does not show itself, drawn in the window: the menu bar set with `cx.set_menu_bar` and
 the context menus opened with `cx.show_menu`. Create one entity of it and place it at the top-left of the window's
 root view with `cx.view`; where the OS shows the menus it draws nothing.
*>
struct MenuBar {
	int[SUBMENU_DEPTH] open_sub; // at each depth of submenus, 1 + the index of the item whose submenu is open; 0 = none
}

<* How many submenus deep the kit's menus open; items of deeper ones show but do not open. *>
const int SUBMENU_DEPTH = 4;

<* An item of an open menu: `depth` submenus down, `index` among its items; -1 = none. *>
struct SubmenuAt {
	int depth;
	int index;
}

<* A menu bar to create as an entity. *>
fn MenuBar menu_bar() => { };

fn void MenuBar.toggle(&self, Cx* cx, int menu) {
	Menus* m = &cx.app.menus;
	m.open = m.open == menu ? -1 : menu;
}

fn void MenuBar.choose(&self, Cx* cx, ulong id) => cx.app.choose_menu(id);

<* Open the submenu of the item at `at`, or with index -1 close those at its depth, and those deeper. *>
fn void MenuBar.open_submenu(&self, Cx* cx, SubmenuAt at) {
	if (self.open_sub[at.depth] == at.index + 1) return cx.skip_render();
	self.open_sub[at.depth] = at.index + 1;
	for (int d = at.depth + 1; d < SUBMENU_DEPTH; d++) self.open_sub[d] = 0;
}

fn void MenuBar.close(&self, Cx* cx) {
	Menus* m = &cx.app.menus;
	m.open = -1;
	m.context_open = false;
}

fn void MenuBar.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	Menus* m = &cx.app.menus;
	cx.watch_menus();
	bool bar = m.support == NONE && m.bar.len;
	if (m.open < 0 && !m.context_open) self.open_sub = { }; // every menu closed
	if (!bar && !m.context_open) {
		cx.box(); // nothing to draw: the OS shows the menus, or there are none
		return;
	}

	cx.@div({ .flex = ROW, .bg = bar ? t.surface : { }, .px = t.space, .border_color = t.border }) {
		if (bar) {
			foreach (i, &menu : m.bar) {
				cx.@div(
					{ .px = t.space, .py = t.space / 2, .rounded = t.radius.md, .hover = { .bg = t.hover } },
					cx.on_click(&MenuBar.toggle, (int)i)
				) {
					cx.text(menu.label, { .nowrap = true });
					if (m.open == i) {
						cx.@popup({ .side = BELOW, .gap = 2 }, { }, cx.on_dismiss(&MenuBar.close)) {
							draw_items(self, cx, m, menu.items, 0);
						};
					}
				};
			}
		}
		if (m.context_open) {
			// the bar sits at the window's top-left corner, so window coordinates are its own
			cx.@popup({ .x = m.context_x, .y = m.context_y, .w = 1, .h = 1 }, { }, cx.on_dismiss(&MenuBar.close)) {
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
			.py = t.space / 2,
			.shadow = t.shadow,
		}
	) {
		bool marks = false; // room for check marks when any item has one, so the labels line up
		foreach (&item : items) if (item.checked) marks = true;
		foreach (i, &item : items) {
			if (!item.label.len && !item.items.len) {
				cx.box({ .h = 1, .my = t.space / 2, .bg = t.border });
				continue;
			}
			Color color = item.disabled ? t.muted : t.text;
			Style row = { .flex = ROW, .gap = t.space * 3, .px = t.space * 1.5f, .py = t.space / 2 };
			if (!item.disabled) row.hover = { .bg = t.hover };
			bool submenu = item.items.len > 0 && depth + 1 < SUBMENU_DEPTH && !item.disabled;
			SubmenuAt at = { depth, submenu ? (int)i : -1 };
			On click = submenu ? cx.on_click(&MenuBar.open_submenu, at) : cx.on_click(&MenuBar.choose, m.id_of(item));
			if (item.disabled) click = { }; // a press on it leaves the menu open
			cx.@div(row, click, cx.on_enter(&MenuBar.open_submenu, at)) {
				if (item.checked) {
					cx.icon(IconName.CHECK, { .w = 12, .color = color });
				} else if (marks) {
					cx.box({ .w = 12 });
				}
				cx.textf(
					"%s%s",
					item.label,
					item.items.len ? " ›" : "",
					style: { .color = color, .nowrap = true, .grow = 1 }
				);
				if (item.keys.len) cx.text(item.keys, { .color = t.muted, .nowrap = true });
				if (submenu && self.open_sub[depth] == i + 1) {
					cx.@popup({ .side = RIGHT, .gap = 2 }, { }) {
						draw_items(self, cx, m, item.items, depth + 1);
					};
				}
			};
		}
	};
}
