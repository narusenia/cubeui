// The menus the kit draws, in its look.
module qbui::kit;
import qbui, qbui::kit::headless;

<* The menus the kit draws where the OS has none; see `kit::headless::MenuBar`. *>
alias MenuBar = headless::MenuBar;

<* An item of an open menu; see `kit::headless::SubmenuAt`. *>
alias SubmenuAt = headless::SubmenuAt;

<* How a menu bar draws the menus in the app's own look; see `kit::headless::MenuBarSkin`. *>
alias MenuBarSkin = headless::MenuBarSkin;

<* How the kit's skin draws the menus; see `kit::headless::MenuBarLook`. *>
alias MenuBarLook = headless::MenuBarLook;

<* Makes the menus' look from the theme, on each render. *>
alias MenuBarLookOf = headless::MenuBarLookOf;

<* How many submenus deep the kit's menus open. *>
const int SUBMENU_DEPTH = headless::SUBMENU_DEPTH;

<* A menu bar to create as an entity, in the kit's look. *>
fn MenuBar menu_bar() => { .skin = &menu_bar_skin };

<*
 The kit's look of the menus: a bar of titles on the surface color, and menus in raised boxes on the popover color,
 with items on the hover color under the pointer, muted keys and disabled items.
*>
fn MenuBarLook menu_bar_look(Theme* t) {
	Style label = { .color = t.text, .nowrap = true, .grow = 1 };
	Style disabled_label = label;
	disabled_label.color = t.muted;
	return {
		.bar = { .flex = ROW, .bg = t.surface, .px = t.space, .border_color = t.border },
		.title = { .px = t.space, .py = t.space / 2, .rounded = t.radius.md, .hover = { .bg = t.hover } },
		.title_text = { .nowrap = true },
		.menu = {
			.flex = COLUMN,
			.bg = t.popover,
			.border = 1,
			.border_color = t.border,
			.rounded = t.radius.md,
			.p = t.space,
			.shadow = t.shadow,
		},
		.separator = { .h = 1, .my = t.space, .bg = t.border },
		.item = {
			.flex = ROW,
			.align = CENTER,
			.gap = t.space * 2,
			.px = t.space * 2,
			.py = t.space * 1.5f,
			.rounded = t.radius.sm,
			.hover = { .bg = t.hover },
		},
		.mark = { .w = 12, .color = t.muted },
		.check = qbui::icon(IconName.CHECK),
		.label = label,
		.disabled_label = disabled_label,
		.keys = { .ml = t.space * 4, .color = t.muted, .font_size = t.font_size.sm, .nowrap = true },
	};
}

<* Draws the menus in the menu bar's `look_of`, or in `menu_bar_look` of the theme. *>
fn void menu_bar_skin(MenuBar* self, Cx* cx) {
	Menus* m = &cx.app.menus;
	bool bar = m.support == NONE && m.bar.len;
	if (!bar && !m.context_open) {
		cx.box(); // nothing to draw: the OS shows the menus, or there are none
		return;
	}

	MenuBarLook look = self.look_of ? self.look_of(cx.theme()) : menu_bar_look(cx.theme());
	Style row = look.bar;
	if (!bar) row.bg = { };
	cx.@div(row) {
		if (bar) {
			foreach (i, &menu : m.bar) {
				headless::@menu_title(cx, self, look.title, (int)i ; bool open) {
					cx.text(menu.label, look.title_text);
					if (open) {
						headless::@menu_popup(cx, { .side = BELOW, .gap = 2 }, { }) {
							draw_items(self, cx, &look, menu.items, 0);
						};
					}
				};
			}
		}
		if (m.context_open) {
			headless::@menu_popup(cx, { .x = m.context_x, .y = m.context_y, .w = 1, .h = 1, .in_window = true }, { }) {
				draw_items(self, cx, &look, m.context, 0);
			};
		}
	};
}

// The items of one open menu, `depth` submenus down, as a column in a raised box.
fn void draw_items(MenuBar* self, Cx* cx, MenuBarLook* look, MenuItem[] items, int depth) @private {
	cx.@div(look.menu) {
		bool marks = false; // room for check marks or icons when any item has one, so the labels line up
		foreach (&item : items) if (item.checked || !item.icon.is_empty()) marks = true;
		foreach (i, &item : items) {
			if (!item.label.len && !item.items.len) {
				cx.box(look.separator);
				continue;
			}
			Style label = item.disabled ? look.disabled_label : look.label;
			Style row = look.item;
			if (item.disabled) {
				row.hover = { };
				row.cursor = DEFAULT;
			}
			headless::@menu_item(cx, self, row, item, depth, (int)i ; bool open) {
				Style mark = look.mark;
				if (item.checked || item.disabled) mark.color = label.color;
				if (item.checked) {
					cx.icon(look.check, mark);
				} else if (!item.icon.is_empty()) {
					cx.icon(item.icon, mark);
				} else if (marks) {
					cx.box({ .w = mark.w });
				}
				cx.textf("%s%s", item.label, item.items.len ? " ›" : "", style: label);
				if (item.keys.len) cx.text(look.format_keys ? format_chord(item.keys, tmem) : item.keys, look.keys);
				if (open) {
					cx.@popup({ .side = RIGHT, .gap = 2 }, { }) {
						draw_items(self, cx, look, item.items, depth + 1);
					};
				}
			};
		}
	};
}
