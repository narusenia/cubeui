// Theme tokens: named colors, spacing and radii that render reads through `cx.theme()`.
module cubeui;
import std::time;

<*
 Named values that styles refer to, so replacing the theme changes the look without changing render code:
 `cx.@div({ .bg = cx.theme().surface, .p = cx.theme().space * 2, .rounded = cx.theme().radius })`.
*>
struct Theme {
	Color background; // the window
	Color surface; // panels and cards on the background
	Color text;
	Color muted; // secondary text
	Color primary; // accents and primary buttons
	Color on_primary; // text on `primary`
	Color border;
	float space; // spacing unit in logical pixels; multiply it for larger gaps
	float radius; // corner radius of controls
	float font_size; // body text
	bool dark; // light text on dark colors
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
	.space = 4,
	.radius = 4,
	.font_size = 13,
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
	.space = 4,
	.radius = 4,
	.font_size = 13,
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
	self.step_theme();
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

fn bool same_colors(Theme a, Theme b) @private {
	foreach (i, c : (Color[]) { a.background, a.surface, a.text, a.muted, a.primary, a.on_primary, a.border }) {
		Color d = ((Color[]) { b.background, b.surface, b.text, b.muted, b.primary, b.on_primary, b.border })[i];
		if (!same_color(c, d)) return false;
	}
	return true;
}

<* Set the theme for the frame time while it moves to a new one, and render every entity again; part of `frame`. *>
fn void App.step_theme(&self) {
	if (!self.theme_moving) return;
	float t = (long)self.theme_duration > 0 ? (float)((long)self.time - (long)self.theme_start)
		/ (float)(long)self.theme_duration
		: 1;
	Theme to = self.theme_to;
	if (t >= 1) {
		self.theme = to;
		self.theme_moving = false;
	} else {
		Theme from = self.theme_from;
		float k = ease::STANDARD.at(t);
		self.theme = to;
		self.theme.background = mix_color(from.background, to.background, k);
		self.theme.surface = mix_color(from.surface, to.surface, k);
		self.theme.text = mix_color(from.text, to.text, k);
		self.theme.muted = mix_color(from.muted, to.muted, k);
		self.theme.primary = mix_color(from.primary, to.primary, k);
		self.theme.on_primary = mix_color(from.on_primary, to.on_primary, k);
		self.theme.border = mix_color(from.border, to.border, k);
	}
	self.fonts.size = self.theme.font_size;
	self.fonts.color = self.theme.text;
	foreach (&slot : self.entities.slots) if (slot.live) slot.dirty = true;
}
