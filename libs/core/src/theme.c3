// Theme tokens: named colors, spacing and radii that render reads through `cx.theme()`.
module qbui;
import std::time;

<*
 Named values that styles refer to, so replacing the theme changes the look without changing render code:
 `cx.@div({ .bg = cx.theme().surface, .p = cx.theme().space * 2, .rounded = cx.theme().radius.md })`.
*>
struct Theme {
	Color background; // the window
	Color surface; // panels and cards on the background
	Color popover; // menus, popups and tooltips above the rest
	Color text;
	Color muted; // secondary text
	Color primary; // accents and primary buttons
	Color on_primary; // text on `primary`
	Color border;
	Color hover; // the background of a row or button under the pointer
	Color selection; // selected text, translucent over it
	Color focus; // the ring around the focused control
	Color danger; // errors and destructive actions
	Color on_danger; // text on `danger`
	Color warning;
	Color success;
	Shadow shadow; // under menus, popups and tooltips
	float space; // spacing unit in logical pixels; multiply it for larger gaps
	Scale radius; // corners: sm for badges and scroll thumbs, md for controls, lg for panels and dialogs
	Scale font_size; // sm for captions, tooltips and line numbers, md for body text, lg for headings
	bool dark; // light text on dark colors
}

<* A size in three steps; md is the one controls and body text take. *>
struct Scale {
	float sm, md, lg;
}

<* Neutral grays with dark text, a blue accent, compact sizes and small radii. The theme a new App starts with. *>
const Theme LIGHT = {
	.background = { 0xfa, 0xfa, 0xfa, 255 },
	.surface = { 0xff, 0xff, 0xff, 255 },
	.text = { 0x09, 0x09, 0x0b, 255 },
	.muted = { 0x71, 0x71, 0x7a, 255 },
	.primary = { 0x1e, 0x66, 0xf5, 255 },
	.on_primary = { 0xff, 0xff, 0xff, 255 },
	.border = { 0xe4, 0xe4, 0xe7, 255 },
	.popover = { 0xff, 0xff, 0xff, 255 },
	.hover = { 0xf4, 0xf4, 0xf5, 255 },
	.selection = { 0x1e, 0x66, 0xf5, 64 },
	.focus = { 0x1e, 0x66, 0xf5, 255 },
	.danger = { 0xdc, 0x26, 0x26, 255 },
	.on_danger = { 0xff, 0xff, 0xff, 255 },
	.warning = { 0xd9, 0x77, 0x06, 255 },
	.success = { 0x16, 0xa3, 0x4a, 255 },
	.shadow = { .y = 2, .blur = 8, .color = { 0, 0, 0, 48 } },
	.space = 4,
	.radius = { .sm = 2, .md = 4, .lg = 8 },
	.font_size = { .sm = 11, .md = 13, .lg = 17 },
};

<* The same neutral grays with light text. *>
const Theme DARK = {
	.background = { 0x09, 0x09, 0x0b, 255 },
	.surface = { 0x18, 0x18, 0x1b, 255 },
	.text = { 0xfa, 0xfa, 0xfa, 255 },
	.muted = { 0xa1, 0xa1, 0xaa, 255 },
	.primary = { 0x89, 0xb4, 0xfa, 255 },
	.on_primary = { 0x09, 0x09, 0x0b, 255 },
	.border = { 0x27, 0x27, 0x2a, 255 },
	.popover = { 0x1f, 0x1f, 0x23, 255 },
	.hover = { 0x27, 0x27, 0x2a, 255 },
	.selection = { 0x89, 0xb4, 0xfa, 64 },
	.focus = { 0x89, 0xb4, 0xfa, 255 },
	.danger = { 0xf8, 0x71, 0x71, 255 },
	.on_danger = { 0x09, 0x09, 0x0b, 255 },
	.warning = { 0xfb, 0xbf, 0x24, 255 },
	.success = { 0x4a, 0xde, 0x80, 255 },
	.shadow = { .y = 2, .blur = 8, .color = { 0, 0, 0, 128 } },
	.space = 4,
	.radius = { .sm = 2, .md = 4, .lg = 8 },
	.font_size = { .sm = 11, .md = 13, .lg = 17 },
	.dark = true,
};

<* The App's theme. *>
fn Theme* Cx.theme(&self) => &self.app.theme;

<* How long the colors take to move to a new theme by default. *>
const Duration THEME_TRANSITION = ms(200);

<*
 Move to `theme`: its colors over `duration` (0: at once), its sizes at once. Every entity renders again on each
 frame until it is done, so the same element tree comes back in the new values. The App stops following the system
 appearance; `follow_system_theme` starts it again.
*>
fn void App.set_theme(&self, Theme theme, Duration duration = THEME_TRANSITION) {
	self.follow_system = false;
	move_theme(self, theme, duration);
}

fn void move_theme(App* self, Theme theme, Duration duration) @private {
	if (same_colors(self.theme, theme)) duration = (Duration)0; // nothing to move; the sizes change at once
	self.theme_from = self.theme;
	self.theme_to = theme;
	self.theme_start = self.time;
	self.theme_duration = duration;
	self.theme_moving = true;
	step_theme(self);
}

<*
 Show `light` or `dark` as the system appearance asks, now and whenever it changes while `run` runs; a new App
 follows it with LIGHT and DARK. Without a backend yet it takes effect when `run` starts.
*>
fn void App.follow_system_theme(&self, Theme light = LIGHT, Theme dark = DARK) {
	self.system_themes = { light, dark };
	self.follow_system = true;
	if (self.platform) move_theme(self, self.platform.dark() ? dark : light, (Duration)0);
}

// Switch to the theme of the system appearance; at once when `duration` is 0.
fn void apply_system_theme(App* self, Duration duration) @private {
	if (!self.follow_system || !self.platform) return;
	move_theme(self, self.system_themes[self.platform.dark() ? 1 : 0], duration);
}

// Every color of the theme, the shadow's too, is compared and mixed; a new Color field needs nothing here.
fn bool same_colors(Theme a, Theme b) @private {
	$foreach $m : Theme::members:
		$if $Typeof(a.$m)::typeid == Color::typeid:
			if (!same_color(a.$m, b.$m)) return false;
		$endif
	$endforeach
	return same_color(a.shadow.color, b.shadow.color);
}

fn void mix_colors(Theme* out, Theme from, Theme to, float k) @private {
	$foreach $m : Theme::members:
		$if $Typeof(from.$m)::typeid == Color::typeid:
			out.$m = mix_color(from.$m, to.$m, k);
		$endif
	$endforeach
	out.shadow.color = mix_color(from.shadow.color, to.shadow.color, k);
}

<* Set the theme for the frame time while it moves to a new one, and render every entity again; part of `frame`. *>
fn void step_theme(App* self) @private {
	if (!self.theme_moving) return;
	float t = (long)self.theme_duration > 0 ? (float)(self.time - self.theme_start) / (float)self.theme_duration : 1;
	Theme to = self.theme_to;
	if (t >= 1) {
		self.theme = to;
		self.theme_moving = false;
	} else {
		Theme from = self.theme_from;
		float k = ease::STANDARD.at(t);
		self.theme = to;
		mix_colors(&self.theme, from, to, k);
	}
	self.fonts.size = self.theme.font_size.md;
	self.fonts.color = self.theme.text;
	foreach (&slot : self.entities.slots) if (slot.live) slot.dirty = true;
}

<* Move the App to `theme`, as `App.set_theme` does, from a handler or render. *>
fn void Cx.set_theme(&self, Theme theme, Duration duration = THEME_TRANSITION) => self.app.set_theme(theme, duration);

<* Follow the system appearance with `light` and `dark`, as `App.follow_system_theme` does, from a handler or render. *>
fn void Cx.follow_system_theme(
	&self,
	Theme light = LIGHT,
	Theme dark = DARK
) => self.app.follow_system_theme(light, dark);
