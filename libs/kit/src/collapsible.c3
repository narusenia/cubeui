// A collapsible section in the kit's look: a header with a chevron that opens and closes the content under it.
module qbui::kit;
import qbui, qbui::kit::headless;

<*
 A header with `title` and a chevron, which sends the message of `toggle` when clicked or with Enter or Space, and
 under it the body while `open`. The app keeps `open` and flips it in the handler. With `content`, a Measure the app
 keeps, the body's height moves as it opens and closes (`headless::@collapse`). `muted` draws the title in the theme's
 muted color, as for an agent's reasoning.
*>
macro void @collapsible(
	Cx* cx,
	String title,
	bool open,
	On toggle,
	Measure* content = null,
	bool muted = false; @body()
) {
	Theme* t = cx.theme();
	cx.@div({ .flex = COLUMN }) {
		Style header = {
			.flex = ROW,
			.align = CENTER,
			.gap = t.space,
			.py = t.space,
			.rounded = t.radius.sm,
			.border = 1,
			.border_color = { },
			.focused = { .border_color = t.focus },
			.cursor = POINTER,
		};
		Color color = muted ? t.muted : t.text;
		headless::@button(cx, header, toggle) {
			cx.icon(open ? Lucide.CHEVRON_DOWN : Lucide.CHEVRON_RIGHT, { .w = 14, .color = t.muted });
			cx.text(title, { .color = color, .nowrap = true });
		};
		headless::@collapse(cx, open, content) {
			@body();
		};
	};
}
