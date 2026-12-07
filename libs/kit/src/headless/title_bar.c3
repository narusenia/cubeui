// A title bar of the app's own, for a window whose content reaches its top edge; its look is the caller's.
module qbui::kit::headless;
import qbui, std::os::env;

<* Height of a title bar, in logical pixels; the same as a tab strip's. *>
const float TITLE_BAR_HEIGHT = 32;

<* `WindowOptions.traffic_lights` that centers the macOS buttons in a title bar `TITLE_BAR_HEIGHT` tall. *>
const float[<2>] TRAFFIC_LIGHTS = { 12, 9 };

<* Room the macOS buttons take at the left of a title bar, in logical pixels. *>
const float TRAFFIC_LIGHTS_WIDTH = 78;

<* Width of the minimize, maximize and close buttons a frameless window draws, in logical pixels. *>
const float WINDOW_BUTTON_WIDTH = 36;

<* What a title bar shows, and the handlers of its window buttons from `cx.on_click`. *>
struct TitleBar {
	String title; // such as the open folder
	String detail; // muted after it, such as the file shown
	bool modified; // a dot after them
	Titlebar frame; // TRANSPARENT: room for the macOS buttons; NONE: buttons of its own; STANDARD = `title_bar_frame()`
	On on_minimize; // a method that calls `cx.minimize_window()`; empty = no button
	On on_maximize; // calls `cx.toggle_maximized()`
	On on_close; // asks to close, such as with `app.request_close()`
}

<* How `@title_bar` draws a title bar: styles of its parts. *>
struct TitleBarLook {
	Style bar; // the row that drags the window, such as `TITLE_BAR_HEIGHT` tall
	Style content; // the row of the title, after the room for the macOS buttons, which counts its left padding
	Style title; // the text of the title
	Style detail; // the text of the detail, and the dash between the title and it
	Style modified; // the dot after them
	Style window_button; // the minimize and maximize buttons of a frameless window
	Style close_button; // its close button
	Style button_icon; // the icon in a window button
	Icon minimize;
	Icon maximize;
	Icon close;
	Style rule; // a line under the bar; zero height = none
}

<* Makes a title bar's look from the theme, on each render. *>
alias TitleBarLookOf = fn TitleBarLook(Theme* theme);

<* The frame a window with a title bar of the app's own asks for: `TRANSPARENT` on macOS, `NONE` elsewhere. *>
fn Titlebar title_bar_frame() => env::DARWIN ? Titlebar.TRANSPARENT : Titlebar.NONE;

<*
 A title bar drawn with `look` that drags the window, for a window opened with `.titlebar = title_bar_frame(),
 .traffic_lights = TRAFFIC_LIGHTS`: the body renders its content in the row of `look.content`, after room for the
 macOS buttons on a transparent title bar; a frameless window gets the buttons of the handlers `bar` sets on the
 right. `bar.title`, `detail` and `modified` are the body's to show, as `title_bar` does.
*>
macro void @title_bar(Cx* cx, TitleBar bar, TitleBarLook look; @body()) {
	Titlebar frame = bar.frame == STANDARD ? title_bar_frame() : bar.frame;
	Style row = look.bar;
	row.flex = ROW;
	row.drag = true;
	Style content = look.content;
	content.flex = ROW;
	cx.@div(row) {
		cx.@div(content) {
			if (frame == TRANSPARENT) cx.box({ .w = TRAFFIC_LIGHTS_WIDTH - content.layout().padding.left });
			@body();
		};
		if (frame == NONE) {
			window_button(cx, look.minimize, bar.on_minimize, look.window_button, look.button_icon);
			window_button(cx, look.maximize, bar.on_maximize, look.window_button, look.button_icon);
			window_button(cx, look.close, bar.on_close, look.close_button, look.button_icon);
		}
	};
	if (look.rule.h) cx.box(look.rule);
}

<* A title bar drawn with `look`, showing `bar.title`, a dash and `bar.detail`, and a dot when `bar.modified`. *>
fn void title_bar(Cx* cx, TitleBar bar, TitleBarLook look) {
	@title_bar(cx, bar, look) {
		if (bar.title.len) cx.text(bar.title, look.title);
		if (bar.title.len && bar.detail.len) cx.text("—", look.detail);
		if (bar.detail.len) cx.text(bar.detail, look.detail);
		if (bar.modified) cx.box(look.modified);
	};
}

// A window button with `icon` that sends `on`; none when `on` is empty.
fn void window_button(Cx* cx, Icon icon, On on, Style style, Style icon_style) @private {
	if (!on.envelope) return;
	cx.@div(style, on) {
		cx.icon(icon, icon_style);
	};
}
