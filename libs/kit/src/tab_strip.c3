// Document tabs in the kit's look: a strip that scrolls sideways, each tab with a close button, as in an editor.
module qbui::kit;
import qbui, qbui::kit::headless;

<* Height of a tab strip, in logical pixels. *>
const float TAB_STRIP_HEIGHT = headless::TAB_STRIP_HEIGHT;

<* One tab of `@tab_strip`; see `kit::headless::TabItem`. *>
alias TabItem = headless::TabItem;

<* How `@tab_strip` draws a strip of tabs; see `kit::headless::TabStripLook`. *>
alias TabStripLook = headless::TabStripLook;

<* Makes a tab strip's look from the theme, on each render. *>
alias TabStripLookOf = headless::TabStripLookOf;

<*
 The kit's look of a tab strip: the shown tab on the background like the page under it with a line in the primary
 color across its top, muted titles and icons on the others, a modified dot in the primary color, 1 px lines in the
 border color between tabs, and close and add buttons that show the hover color.
*>
fn TabStripLook tab_strip_look(Theme* t) {
	Style button = {
		.align = CENTER,
		.justify = CENTER,
		.rounded = t.radius.sm,
		.hover = { .bg = t.hover },
		.cursor = POINTER,
	};
	Style close_button = button;
	close_button.w = 18;
	close_button.h = 18;
	Style add_button = button;
	add_button.w = 24;
	add_button.h = 24;
	add_button.mx = t.space;
	return {
		.strip = { .align = CENTER, .grow = 1, .bg = t.surface },
		.tabs = { .grow = 1, .scroll_bar = { .width = 3, .color = t.muted.alpha(64) } },
		.tab = {
			.flex = COLUMN,
			.bg = t.surface,
			.hover = { .bg = t.hover },
			.focused = { .border_color = t.focus },
			.cursor = POINTER,
		},
		.shown_tab = {
			.flex = COLUMN,
			.bg = t.background,
			.hover = { .bg = t.background },
			.focused = { .border_color = t.focus },
			.cursor = POINTER,
		},
		.marker = { .h = 2, .bg = t.primary },
		.label = {
			.flex = ROW,
			.align = CENTER,
			.grow = 1,
			.pl = t.space * 2.5f,
			.pr = t.space * 1.5f,
			.gap = t.space * 1.5f
		},
		.icon = { .w = t.font_size.sm + 2, .color = t.muted },
		.shown_icon = { .w = t.font_size.sm + 2, .color = t.text },
		.modified = { .w = 6, .h = 6, .rounded = 3, .bg = t.primary },
		.title = { .color = t.muted, .font_size = t.font_size.sm + 1, .nowrap = true },
		.shown_title = { .color = t.text, .font_size = t.font_size.sm + 1, .nowrap = true },
		.detail = { .color = t.muted, .font_size = t.font_size.sm, .nowrap = true },
		.close_button = close_button,
		.close_icon = { .w = 10, .color = t.muted },
		.close = qbui::icon(Lucide.X),
		.divider = { .w = 1, .bg = t.border },
		.add_button = add_button,
		.add_icon = { .w = 13, .color = t.muted },
		.add = qbui::icon(Lucide.PLUS),
	};
}

<*
 A strip of document tabs that scrolls sideways in `scroll`, the one at `active` (-1 = none) marked on top. Choosing a
 tab, by clicking it or with Left and Right while one has the focus, runs `select` with its index; its close button or
 a middle click runs `close`: both `fn void T.method(&self, Cx* cx, usz index)` of the rendering entity. With
 `on_add`, a + button after the tabs sends it. It draws in `look_of`, or in `tab_strip_look` of the theme;
 `kit::headless::@tab_strip` draws it with content of the app's own.
 `kit::@tab_strip(cx, self.tabs.array_view(), self.active, &self.tab_scroll, &Main.show, &Main.close_tab);`
*>
macro void @tab_strip(
	Cx* cx,
	TabItem[] items,
	sz active,
	Scroll* scroll,
	select,
	close,
	On on_add = { },
	float height = TAB_STRIP_HEIGHT,
	TabStripLookOf look_of = null
) {
	TabStripLook look = look_of ? look_of(cx.theme()) : tab_strip_look(cx.theme());
	headless::@tab_strip(cx, items, active, scroll, select, close, look, on_add, height ; usz index, bool shown) {
		headless::tab_label(cx, items[index], shown, &look, index, close);
	};
}
