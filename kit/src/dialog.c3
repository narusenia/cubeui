// Dialogs: a panel in the middle of the window over a scrim that takes every press until the dialog closes.
module qbui::kit;
import qbui;

<*
 A modal dialog with `title` above the body, in a panel `width` logical pixels wide in the middle of the window. The
 rest of the window is dimmed and takes no presses while it shows; Escape sends the message of `on_close`, a handler
 from `cx.on_click`. The app shows it while its state says so: `if (self.confirming) kit::@dialog(cx, "Delete?",
 cx.on_click(&Main.cancel)) { ... };`
*>
macro void @dialog(Cx* cx, String title, On on_close, float width = 360; @body()) {
	Theme* t = cx.theme();
	On dismiss = { .kind = DISMISS, .envelope = on_close.envelope };
	cx.@popup(
		{ .side = COVER },
		{ .flex = COLUMN, .align = CENTER, .justify = CENTER, .bg = { 0, 0, 0, 96 } },
		dismiss
	) {
		cx.@div(
			{
				.flex = COLUMN,
				.w = width,
				.gap = t.space * 3,
				.p = t.space * 5,
				.bg = t.popover,
				.border = 1,
				.border_color = t.border,
				.rounded = t.radius.lg,
				.shadow = t.shadow,
			}
		) {
			cx.text(title, { .font_size = t.font_size.lg, .color = t.text });
			@body();
		};
	};
}
