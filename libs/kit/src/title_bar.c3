// A title bar of the app's own in the kit's look, for a window whose content reaches its top edge, as in an editor.
module qbui::kit;
import qbui, qbui::kit::headless;

<* Height of a title bar, in logical pixels; the same as a tab strip's. *>
const float TITLE_BAR_HEIGHT = headless::TITLE_BAR_HEIGHT;

<* `WindowOptions.traffic_lights` that centers the macOS buttons in a title bar `TITLE_BAR_HEIGHT` tall. *>
const float[<2>] TRAFFIC_LIGHTS = headless::TRAFFIC_LIGHTS;

<* Room the macOS buttons take at the left of a title bar, in logical pixels. *>
const float TRAFFIC_LIGHTS_WIDTH = headless::TRAFFIC_LIGHTS_WIDTH;

<* Width of the minimize, maximize and close buttons a frameless window draws, in logical pixels. *>
const float WINDOW_BUTTON_WIDTH = headless::WINDOW_BUTTON_WIDTH;

<* What `title_bar` shows, and the handlers of its window buttons; see `kit::headless::TitleBar`. *>
alias TitleBar = headless::TitleBar;

<* How `title_bar` draws a title bar; see `kit::headless::TitleBarLook`. *>
alias TitleBarLook = headless::TitleBarLook;

<* Makes a title bar's look from the theme, on each render. *>
alias TitleBarLookOf = headless::TitleBarLookOf;

<* The frame a window with `title_bar` asks for: `TRANSPARENT` on macOS, `NONE` elsewhere. *>
fn Titlebar title_bar_frame() => headless::title_bar_frame();

<*
 The kit's look of a title bar: `TITLE_BAR_HEIGHT` tall on the surface color with a line in the border color under
 it, the title in the text color and the detail muted, a modified dot in the primary color, and window buttons that
 show the hover color, the close button the danger color.
*>
fn TitleBarLook title_bar_look(Theme* t) {
	Style button = {
		.w = WINDOW_BUTTON_WIDTH,
		.h = TITLE_BAR_HEIGHT,
		.align = CENTER,
		.justify = CENTER,
		.hover = { .bg = t.hover },
		.pressed = { .bg = t.hover }
	};
	Style close_button = button;
	close_button.hover = { .bg = t.danger };
	close_button.pressed = { .bg = t.danger };
	return {
		.bar = { .align = CENTER, .h = TITLE_BAR_HEIGHT, .bg = t.surface },
		.content = { .align = CENTER, .grow = 1, .px = t.space * 3, .gap = t.space * 1.5f },
		.title = { .color = t.text, .font_size = t.font_size.sm, .nowrap = true },
		.detail = { .color = t.muted, .font_size = t.font_size.sm, .nowrap = true },
		.modified = { .w = 6, .h = 6, .rounded = 3, .bg = t.primary },
		.window_button = button,
		.close_button = close_button,
		.button_icon = { .w = 12, .color = t.muted },
		.minimize = qbui::icon(Lucide.MINUS),
		.maximize = qbui::icon(Lucide.SQUARE),
		.close = qbui::icon(Lucide.X),
		.rule = { .h = 1, .bg = t.border },
	};
}

<*
 A title bar of the app's own that drags the window, and a line under it, for a window opened with `.titlebar =
 kit::title_bar_frame(),
 .traffic_lights = kit::TRAFFIC_LIGHTS`: the title and detail, and on a frameless window its own buttons on the right,
 in `look_of` or in `title_bar_look` of the theme. `kit::headless::@title_bar` draws one with content of its own.
*>
fn void title_bar(Cx* cx, TitleBar bar, TitleBarLookOf look_of = null) {
	headless::title_bar(cx, bar, look_of ? look_of(cx.theme()) : title_bar_look(cx.theme()));
}
