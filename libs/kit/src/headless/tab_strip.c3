// Document tabs: a strip that scrolls sideways, each tab with a close button, as in an editor; its look is the caller's.
module qbui::kit::headless;
import qbui;

<* Height of a tab strip, in logical pixels. *>
const float TAB_STRIP_HEIGHT = 32;

<* One tab of `@tab_strip`. *>
struct TabItem {
	ulong id; // stays the same while the tab moves or others close; not 0
	String label;
	String detail; // muted beside the label, such as the folder that tells two same names apart; empty = none
	bool modified; // a dot before the label
	Icon icon; // before the label, such as `kit::file_icon(name)`; zero = none
}

<* How `@tab_strip` draws a strip of tabs: styles of its parts. *>
struct TabStripLook {
	Style strip; // the row of the tabs and the add button
	Style tabs; // the row of the tabs, which scrolls sideways under its `scroll_bar`
	Style tab; // a tab that is not shown, a column of its marker and its label
	Style shown_tab; // the shown tab
	Style marker; // across the top of the shown tab, such as an accent line; other tabs get the room empty
	Style label; // the row of a tab's content; a middle click on it closes the tab
	Style icon; // a tab's icon, before its title
	Style shown_icon; // the shown tab's icon
	Style modified; // the dot of a tab with changes not saved
	Style title; // the text of a tab
	Style shown_title; // the text of the shown tab
	Style detail; // the text after a tab's title
	Style close_button; // closes a tab
	Style close_icon; // the icon in it
	Icon close; // in the close button
	Style divider; // after each tab; zero width = none
	Style add_button; // after the tabs, with `on_add`
	Style add_icon; // the icon in it
	Icon add; // in the add button
}

<* Makes a tab strip's look from the theme, on each render. *>
alias TabStripLookOf = fn TabStripLook(Theme* theme);

<*
 A strip of `items` that scrolls sideways in `scroll`, the one at `active` (-1 = none) shown, drawn with `look`; the
 body renders the content of the tab at `index` in the row of `look.label`, with whether it is the shown one, such as
 with `tab_label`. Choosing a tab, by clicking it or with Left and Right while one has the focus, runs `select` with
 its index; a middle click on its label runs `close`: both `fn void T.method(&self, Cx* cx, usz index)` of the
 rendering entity. With `on_add`, a button after the tabs sends it.
*>
macro void @tab_strip(
	Cx* cx,
	TabItem[] items,
	sz active,
	Scroll* scroll,
	select,
	close,
	TabStripLook look,
	On on_add = { },
	float height = TAB_STRIP_HEIGHT; @body(usz index, bool shown)
) {
	Style strip = look.strip;
	strip.flex = ROW;
	strip.h = height;
	Style tabs = look.tabs;
	tabs.flex = ROW;
	tabs.h = height;
	tabs.scroll = scroll;
	cx.@div(strip) {
		cx.@div(tabs) {
			foreach (usz i, item : items) {
				bool shown = (sz)i == active;
				Style tab = shown ? look.shown_tab : look.tab;
				tab.h = height;
				tab.key = item.id;
				@tab(cx, tab, i, (usz)items.len, active >= 0 ? (usz)active : 0, select ; bool unused) {
					Style marker = look.marker;
					if (!shown) marker.bg = { };
					if (marker.h) cx.box(marker);
					cx.@div(look.label, cx.on_middle_click(close, i)) {
						@body(i, shown);
					};
				};
				if (look.divider.w) {
					Style divider = look.divider;
					divider.h = height;
					cx.box(divider);
				}
			}
		};
		if (on_add.envelope) {
			cx.@div(look.add_button, on_add) {
				cx.icon(look.add, look.add_icon);
			};
		}
	};
}

<*
 The content of a tab of `@tab_strip` drawn with `look`: the icon, the modified dot, the title, the detail and a close
 button that runs `close` with `index`, as the styled kit's tab strip shows them.
*>
macro void tab_label(Cx* cx, TabItem item, bool shown, TabStripLook* look, usz index, close) {
	if (!item.icon.is_empty()) cx.icon(item.icon, shown ? look.shown_icon : look.icon);
	if (item.modified) cx.box(look.modified);
	cx.text(item.label, shown ? look.shown_title : look.title);
	if (item.detail.len) cx.text(item.detail, look.detail);
	cx.@div(look.close_button, cx.on_click(close, index)) {
		cx.icon(look.close, look.close_icon);
	};
}
