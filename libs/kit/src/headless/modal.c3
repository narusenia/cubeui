// Modal layers: a scrim over the whole window that takes every press until the app closes it.
module qbui::kit::headless;
import qbui;

<*
 A scrim with `style` over the whole window, holding the body, such as a dialog's panel: the rest of the window takes no
 presses and keeps the focus inside while it shows, and Escape sends the message of `on_close`, a handler from
 `cx.handler`. The app shows it while its state says so. Further handlers, such as `cx.key_sends`, go on the scrim,
 where keys start while nothing inside has the focus.
*>
macro void @modal(Cx* cx, On on_close, Style style, ...; @body()) {
	On dismiss = { .kind = DISMISS, .envelope = on_close.envelope };
	cx.@popup({ .side = COVER }, style, dismiss, ...$vaarg) {
		@body();
	};
}

<*
 A modal dialog's behavior around a panel of the app's own look: the scrim with `scrim` over the window, as `@modal`
 makes it, and in it a panel with `panel` holding the body. Escape sends the message of `on_close`; Enter sends
 `on_confirm` unless something inside takes it first, such as a focused button or a text field. Both are handlers from
 `cx.handler` or `cx.on_click`; `{ }` sends nothing. The scrim centers the panel unless `scrim` places it otherwise.
*>
macro void @dialog_area(Cx* cx, On on_close, On on_confirm, Style scrim, Style panel; @body()) {
	@modal(cx, on_close, scrim, cx.key_sends("enter", on_confirm)) {
		cx.@div(panel) {
			@body();
		};
	};
}
