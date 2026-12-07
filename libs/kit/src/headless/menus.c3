// Menus drawn in the window, where the OS has none: the menu bar and context menus of `cx.set_menu_bar` and
// `cx.show_menu`; their look is the menu bar's skin's.
module qbui::kit::headless;
import qbui;

<*
 The menus the App's platform does not show itself, drawn in the window: the menu bar set with `cx.set_menu_bar` and
 the context menus opened with `cx.show_menu`. Create one entity of it and place it at the top-left of the window's
 root view with `cx.view`; where the OS shows the menus it draws nothing.
*>
struct MenuBar {
	MenuBarSkin skin; // draws the menus, with `@menu_title`, `@menu_popup` and `@menu_item`; null = nothing
	int[SUBMENU_DEPTH] open_sub; // at each depth of submenus, 1 + the index of the item whose submenu is open; 0 = none
	MenuBarLookOf look_of; // the look the styled kit's skin draws in, made on each render; null = `kit::menu_bar_look`
}

<*
 How the styled kit's skin draws the menus: styles of the bar and of the open menus, and the check mark. Make one with
 the styled kit's `menu_bar_look` and change the fields that differ.
*>
struct MenuBarLook {
	Style bar; // the row of the menus' titles where the OS has none; without its `bg` when only a context menu is open
	Style title; // a menu's title, which opens it
	Style title_text; // the text of a title
	Style menu; // an open menu, a column of its items
	Style separator; // the line of an item with neither a label nor items
	Style item; // an item, a row of its mark, label and keys; a disabled one loses its `hover` and `cursor`
	// the check mark of a checked item, in its label's color, or an item's icon, in this color; when any item of a
	// menu has one, the others get the room empty
	Style mark;
	Icon check; // the check mark
	Style label; // the label of an item
	Style disabled_label; // the label of a disabled item
	Style keys; // the keys after an item's label
	bool format_keys; // show the keys as `kit::format_chord` writes them, such as ⌘S, in place of as they are written
}

<* Makes the menus' look from the theme, on each render. *>
alias MenuBarLookOf = fn MenuBarLook(Theme* theme);

<* How many submenus deep the kit's menus open; items of deeper ones show but do not open. *>
const int SUBMENU_DEPTH = 4;

<* An item of an open menu: `depth` submenus down, `index` among its items; -1 = none. *>
struct SubmenuAt {
	int depth;
	int index;
}

<* How a menu bar draws the menus: the bar where `cx.app.menus.support` is NONE, and the open context menu. *>
alias MenuBarSkin = fn void(MenuBar* self, Cx* cx);

<* A menu bar to create as an entity, without a skin. *>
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
	Menus* m = &cx.app.menus;
	cx.watch_menus();
	if (m.open < 0 && !m.context_open) self.open_sub = { }; // every menu closed
	if (self.skin) return self.skin(self, cx);
	cx.box();
}

<*
 The title of the menu bar's menu at `index`, with `style`: a click opens or closes the menu, which the body gets
 whether it is open, to show it with `@menu_popup` and `SubmenuAt` items.
*>
macro void @menu_title(Cx* cx, MenuBar* bar, Style style, int index; @body(bool open)) {
	cx.@div(style, cx.on_click(&MenuBar.toggle, index)) {
		@body(cx.app.menus.open == index);
	};
}

<*
 A popup that holds an open menu: under its title (`BELOW`), or for the context menu `{ .x, .y }` from
 `cx.app.menus`. A press outside or Escape closes every menu. `style` is the popup's box; the body draws the items with
 `@menu_item`. A submenu goes in a plain `cx.@popup({ .side = RIGHT })` inside its item, so a press on the menu around
 it does not count as outside.
*>
macro void @menu_popup(Cx* cx, Popup popup, Style style; @body()) {
	cx.@popup(popup, style, cx.on_dismiss(&MenuBar.close)) {
		@body();
	};
}

<*
 The item at `index` of a menu `depth` submenus down, with `style`: a click sends its message and closes the menus, or
 for an item with a submenu opens it, as does the pointer resting on it; a disabled item does nothing. The body gets
 whether its submenu is open, to draw it in a `@menu_popup` beside it. Separators (items with neither a label nor
 items) are the app's to draw, with no handlers.
*>
macro void @menu_item(Cx* cx, MenuBar* bar, Style style, MenuItem* item, int depth, int index; @body(bool open)) {
	bool submenu = item.items.len > 0 && depth + 1 < SUBMENU_DEPTH && !item.disabled;
	SubmenuAt at = { depth, submenu ? index : -1 };
	On click = submenu ? cx.on_click(&MenuBar.open_submenu, at)
		: cx.on_click(&MenuBar.choose, cx.app.menus.id_of(item));
	if (item.disabled) click = { }; // a press on it leaves the menu open
	cx.@div(style, click, cx.on_enter(&MenuBar.open_submenu, at)) {
		@body(submenu && bar.open_sub[depth] == index + 1);
	};
}
