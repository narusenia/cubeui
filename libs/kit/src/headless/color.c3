// Colors as hue, saturation, value and alpha, written as hex, and the stops of a gradient being edited.
module qbui::kit::headless;
import qbui, std::math, std::core::string, std::core::ascii;

<* A color as hue (degrees, 0 to 360), saturation, value and alpha (0 to 1), as a color picker edits it. *>
struct Hsva {
	float h, s, v, a;
}

<* `c` as hue, saturation, value and alpha; a gray gets hue 0. *>
fn Hsva hsva_of(Color c) {
	float r = c.r / 255f;
	float g = c.g / 255f;
	float b = c.b / 255f;
	float most = math::max(r, math::max(g, b));
	float least = math::min(r, math::min(g, b));
	float d = most - least;
	float h = 0;
	if (d > 0) {
		if (most == r) {
			h = 60 * (g - b) / d;
		} else if (most == g) {
			h = 60 * ((b - r) / d + 2);
		} else {
			h = 60 * ((r - g) / d + 4);
		}
		if (h < 0) h += 360;
	}
	return { h, most > 0 ? d / most : 0, most, c.a / 255f };
}

fn char channel(float x) @private => (char)math::clamp((int)math::round(x * 255), 0, 255);

<* The color of `self`, each channel rounded to the nearest of 256. *>
fn Color Hsva.color(&self) {
	float h = (self.h % 360 + 360) % 360 / 60;
	float c = self.v * self.s;
	float x = c * (1 - math::abs(h % 2 - 1));
	float[3] rgb;
	switch ((int)h) {
		case 0: rgb = { c, x, 0 };
		case 1: rgb = { x, c, 0 };
		case 2: rgb = { 0, c, x };
		case 3: rgb = { 0, x, c };
		case 4: rgb = { x, 0, c };
		default: rgb = { c, 0, x };
	}
	float m = self.v - c;
	return { channel(rgb[0] + m), channel(rgb[1] + m), channel(rgb[2] + m), channel(self.a) };
}

<*
 Set `self` to `c`, keeping the hue when `c` is a gray and the saturation when it is black, so that a picker's marks
 stay where they were.
*>
fn void Hsva.set_color(&self, Color c) {
	Hsva n = hsva_of(c);
	if (n.s == 0) n.h = self.h;
	if (n.v == 0) n.s = self.s;
	*self = n;
}

<* `c` as `#rrggbb`, or `#rrggbbaa` when it is not opaque. Temporary memory. *>
fn String hex_of(Color c) {
	if (c.a == 255) return string::tformat("#%02x%02x%02x", c.r, c.g, c.b);
	return string::tformat("#%02x%02x%02x%02x", c.r, c.g, c.b, c.a);
}

<* The color written as hex, with or without `#`: `rgb`, `rgba`, `rrggbb` or `rrggbbaa`; nothing for anything else. *>
fn Color? parse_hex(String text) {
	text = text.trim();
	if (text.len && text[0] == '#') text = text[1..];
	uint[8] digits;
	foreach (i, ch : text) {
		if (i >= 8 || !ascii::is_xdigit(ch)) return NOT_FOUND~;
		digits[i] = ascii::is_digit(ch) ? ch - '0' : (ascii::to_lower(ch) - 'a' + 10);
	}
	switch (text.len) {
		case 3:
		case 4:
			Color c = { (char)(digits[0] * 17), (char)(digits[1] * 17), (char)(digits[2] * 17), 255 };
			if (text.len == 4) c.a = (char)(digits[3] * 17);
			return c;
		case 6:
		case 8:
			Color c = {
				(char)(digits[0] * 16 + digits[1]),
				(char)(digits[2] * 16 + digits[3]),
				(char)(digits[4] * 16 + digits[5]),
				255
			};
			if (text.len == 8) c.a = (char)(digits[6] * 16 + digits[7]);
			return c;
		default:
			return NOT_FOUND~;
	}
}

fn char mix(char a, char b, float t) @private => (char)math::round((float)a + ((float)b - (float)a) * t);

<* The color of `g` at `at`, 0 to 1, between the stops around it. *>
fn Color gradient_color_at(Gradient* g, float at) {
	if (g.count == 0) return { };
	if (at <= g.stops[0].at) return g.stops[0].color;
	for (int i = 1; i < g.count; i++) {
		GradientStop* a = &g.stops[i - 1];
		GradientStop* b = &g.stops[i];
		if (at > b.at) continue;
		float t = b.at > a.at ? (at - a.at) / (b.at - a.at) : 1;
		return {
			mix(a.color.r, b.color.r, t),
			mix(a.color.g, b.color.g, t),
			mix(a.color.b, b.color.b, t),
			mix(a.color.a, b.color.a, t),
		};
	}
	return g.stops[g.count - 1].color;
}

<*
 Add a stop to `g` at `at` in the color the gradient has there, keeping the stops in order; returns its index, or
 nothing when `g` holds GRADIENT_STOPS already.
*>
fn int? gradient_add_stop(Gradient* g, float at) {
	if (g.count >= qbui::GRADIENT_STOPS) return NOT_FOUND~;
	at = math::clamp(at, 0f, 1f);
	GradientStop stop = { gradient_color_at(g, at), at };
	int i = g.count;
	for (; i > 0 && g.stops[i - 1].at > at; i--) g.stops[i] = g.stops[i - 1];
	g.stops[i] = stop;
	g.count++;
	return i;
}

<* Move stop `i` of `g` to `at`, within 0 to 1, keeping the stops in order; returns where it went. *>
fn int gradient_move_stop(Gradient* g, int i, float at) {
	g.stops[i].at = math::clamp(at, 0f, 1f);
	for (; i > 0 && g.stops[i - 1].at > g.stops[i].at; i--) swap_stops(g, i - 1, i);
	for (; i + 1 < g.count && g.stops[i + 1].at < g.stops[i].at; i++) swap_stops(g, i, i + 1);
	return i;
}

fn void swap_stops(Gradient* g, int i, int j) @private {
	GradientStop t = g.stops[i];
	g.stops[i] = g.stops[j];
	g.stops[j] = t;
}

<* Remove stop `i` of `g`, unless that would leave fewer than two; returns whether it went. *>
fn bool gradient_remove_stop(Gradient* g, int i) {
	if (g.count <= 2) return false;
	for (int j = i; j + 1 < g.count; j++) g.stops[j] = g.stops[j + 1];
	g.count--;
	return true;
}
