// A title bar of the app's own, for a window whose content reaches its top edge, as in an editor.
module qbui::kit;
import qbui, std::os::env;

<* Height of a title bar, in logical pixels; the same as a tab strip's. *>
const float TITLE_BAR_HEIGHT = 32;

<* `WindowOptions.traffic_lights` that centers the macOS buttons in a title bar `TITLE_BAR_HEIGHT` tall. *>
const float[<2>] TRAFFIC_LIGHTS = { 12, 9 };

<* Room the macOS buttons take at the left of a title bar, in logical pixels. *>
const float TRAFFIC_LIGHTS_WIDTH = 78;

<* Width of the minimize, maximize and close buttons a frameless window draws, in logical pixels. *>
const float WINDOW_BUTTON_WIDTH = 36;

<* What `title_bar` shows, and the handlers of its window buttons from `cx.on_click`. *>
struct TitleBar {
	String title; // such as the open folder
	String detail; // muted after it, such as the file shown
	bool modified; // a dot in the primary color after them
	Titlebar frame; // TRANSPARENT: room for the macOS buttons; NONE: buttons of its own; STANDARD = `title_bar_frame()`
	On on_minimize; // a method that calls `cx.minimize_window()`; empty = no button
	On on_maximize; // calls `cx.toggle_maximized()`
	On on_close; // asks to close, such as with `app.request_close()`
}

<* The frame a window with `title_bar` asks for: `TRANSPARENT` on macOS, `NONE` elsewhere. *>
fn Titlebar title_bar_frame() => env::DARWIN ? Titlebar.TRANSPARENT : Titlebar.NONE;

<*
 A title bar of the app's own that drags the window, and a line under it, for a window opened with `.titlebar =
 kit::title_bar_frame(),
 .traffic_lights = kit::TRAFFIC_LIGHTS`: the title and detail, and on a frameless window its own buttons on the right.
*>
fn void title_bar(Cx* cx, TitleBar bar) {
	Theme* t = cx.theme();
	Titlebar frame = bar.frame == STANDARD ? title_bar_frame() : bar.frame;
	Style label = { .color = t.muted, .font_size = t.font_size.sm, .nowrap = true };
	cx.@div({ .flex = ROW, .align = CENTER, .h = TITLE_BAR_HEIGHT, .bg = t.surface, .drag = true }) {
		cx.@div({ .flex = ROW, .align = CENTER, .grow = 1, .px = t.space * 3, .gap = t.space * 1.5f }) {
			if (frame == TRANSPARENT) cx.box({ .w = TRAFFIC_LIGHTS_WIDTH - t.space * 3 });
			if (bar.title.len) cx.text(bar.title, { .color = t.text, .font_size = t.font_size.sm, .nowrap = true });
			if (bar.title.len && bar.detail.len) cx.text("—", label);
			if (bar.detail.len) cx.text(bar.detail, label);
			if (bar.modified) cx.box({ .w = 6, .h = 6, .rounded = 3, .bg = t.primary });
		};
		if (frame == NONE) {
			window_button(cx, Lucide.MINUS, bar.on_minimize, t.hover);
			window_button(cx, Lucide.SQUARE, bar.on_maximize, t.hover);
			window_button(cx, Lucide.X, bar.on_close, t.danger);
		}
	};
	cx.box({ .h = 1, .bg = t.border });
}

macro void window_button(Cx* cx, icon, On on, Color hover) @private {
	if (!on.envelope) return;
	Theme* t = cx.theme();
	Style style = {
		.w = WINDOW_BUTTON_WIDTH,
		.h = TITLE_BAR_HEIGHT,
		.align = CENTER,
		.justify = CENTER,
		.hover = { .bg = hover },
		.pressed = { .bg = hover }
	};
	cx.@div(style, on) {
		cx.icon(icon, { .w = 12, .color = t.muted });
	};
}
