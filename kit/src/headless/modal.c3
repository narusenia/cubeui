// Modal layers: a scrim over the whole window that takes every press until the app closes it.
module qbui::kit::headless;
import qbui;

<*
 A scrim with `style` over the whole window, holding the body, such as a dialog's panel: the rest of the window takes no
 presses and keeps the focus inside while it shows, and Escape sends the message of `on_close`, a handler from
 `cx.on_click`. The app shows it while its state says so.
*>
macro void @modal(Cx* cx, On on_close, Style style; @body()) {
	On dismiss = { .kind = DISMISS, .envelope = on_close.envelope };
	cx.@popup({ .side = COVER }, style, dismiss) {
		@body();
	};
}
