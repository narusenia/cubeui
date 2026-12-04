// Theme tokens: named colors, spacing and radii that render reads through `cx.theme()`.
module cubeui;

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
}

<* Dark text on light surfaces. The theme a new App starts with. *>
const Theme LIGHT = {
	.background = { 0xef, 0xf1, 0xf5, 255 },
	.surface = { 0xff, 0xff, 0xff, 255 },
	.text = { 0x4c, 0x4f, 0x69, 255 },
	.muted = { 0x8c, 0x8f, 0xa1, 255 },
	.primary = { 0x1e, 0x66, 0xf5, 255 },
	.on_primary = { 0xff, 0xff, 0xff, 255 },
	.border = { 0xcc, 0xd0, 0xda, 255 },
	.space = 8,
	.radius = 8,
	.font_size = 16,
};

<* Light text on dark surfaces. *>
const Theme DARK = {
	.background = { 0x1e, 0x1e, 0x2e, 255 },
	.surface = { 0x31, 0x32, 0x44, 255 },
	.text = { 0xcd, 0xd6, 0xf4, 255 },
	.muted = { 0x7f, 0x84, 0x9c, 255 },
	.primary = { 0x89, 0xb4, 0xfa, 255 },
	.on_primary = { 0x1e, 0x1e, 0x2e, 255 },
	.border = { 0x45, 0x47, 0x5a, 255 },
	.space = 8,
	.radius = 8,
	.font_size = 16,
};

<* The App's theme. *>
fn Theme* Cx.theme(&self) => &self.app.theme;

<* Replace the theme and render every entity again, so the same element tree comes back in the new values. *>
fn void App.set_theme(&self, Theme theme) {
	self.theme = theme;
	foreach (&slot : self.entities.slots) if (slot.live) slot.dirty = true;
}
