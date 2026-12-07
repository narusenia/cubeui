// Document tabs: a strip that scrolls sideways, each tab with a close button, as in an editor.
module qbui::kit;
import qbui, qbui::kit::headless;

<* Height of a tab strip, in logical pixels. *>
const float TAB_STRIP_HEIGHT = 32;

<* One tab of `@tab_strip`. *>
struct TabItem {
	ulong id; // stays the same while the tab moves or others close; not 0
	String label;
	String detail; // muted beside the label, such as the folder that tells two same names apart; empty = none
	bool modified; // a dot in the primary color before the label
	Icon icon; // before the label, such as `kit::file_icon(name)`; zero = none
}

<*
 A strip of document tabs that scrolls sideways in `scroll`, the one at `active` (-1 = none) marked on top. Choosing a
 tab, by clicking it or with Left and Right while one has the focus, runs `select` with its index; its close button or
 a middle click runs `close`: both `fn void T.method(&self, Cx* cx, usz index)` of the rendering entity. With
 `on_add`, a + button after the tabs sends it.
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
	float height = TAB_STRIP_HEIGHT
) {
	Theme* t = cx.theme();
	cx.@div({ .flex = ROW, .align = CENTER, .grow = 1, .h = height, .bg = t.surface }) {
		cx.@div(
			{
				.flex = ROW,
				.grow = 1,
				.h = height,
				.scroll = scroll,
				.scroll_bar = { .width = 3, .color = t.muted.alpha(64) }
			}
		) {
			foreach (usz i, item : items) {
				bool on = (sz)i == active;
				Style tab = {
					.flex = COLUMN,
					.h = height,
					.bg = on ? t.background : t.surface,
					.hover = { .bg = on ? t.background : t.hover },
					.focused = { .border_color = t.focus },
					.cursor = POINTER,
					.key = item.id,
				};
				headless::@tab(cx, tab, i, (usz)items.len, active >= 0 ? (usz)active : 0, select ; bool shown) {
					cx.box({ .h = 2, .bg = on ? t.primary : { } });
					cx.@div(
						{
							.flex = ROW,
							.align = CENTER,
							.grow = 1,
							.pl = t.space * 2.5f,
							.pr = t.space * 1.5f,
							.gap = t.space * 1.5f
						},
						cx.on_middle_click(close, i)
					) {
						if (!item.icon.is_empty()) cx.icon(
							item.icon,
							{ .w = t.font_size.sm + 2, .color = on ? t.text : t.muted }
						);
						if (item.modified) cx.box({ .w = 6, .h = 6, .rounded = 3, .bg = t.primary });
						cx.text(
							item.label,
							{ .color = on ? t.text : t.muted, .font_size = t.font_size.sm + 1, .nowrap = true }
						);
						if (item.detail.len) cx.text(
							item.detail,
							{ .color = t.muted, .font_size = t.font_size.sm, .nowrap = true }
						);
						cx.@div(
							{
								.w = 18,
								.h = 18,
								.align = CENTER,
								.justify = CENTER,
								.rounded = t.radius.sm,
								.hover = { .bg = t.hover },
								.cursor = POINTER
							},
							cx.on_click(close, i)
						) {
							cx.icon(Lucide.X, { .w = 10, .color = t.muted });
						};
					};
				};
				cx.box({ .w = 1, .h = height, .bg = t.border });
			}
		};
		if (on_add.envelope) {
			cx.@div(
				{
					.w = 24,
					.h = 24,
					.mx = t.space,
					.align = CENTER,
					.justify = CENTER,
					.rounded = t.radius.sm,
					.hover = { .bg = t.hover },
					.cursor = POINTER
				},
				on_add
			) {
				cx.icon(Lucide.PLUS, { .w = 13, .color = t.muted });
			};
		}
	};
}
