// Loading indicators: a shimmer over text, skeleton boxes, a spinner, pulsing dots and progress. They hold no state:
// the animated ones read the frame time and render their entity again on the next frame while they are shown.
module qbui::kit;
import qbui, std::math, std::time, std::collections::list;

<* How long a shimmer's band takes to cross its text or box, and a spinner one turn. *>
const Duration SHIMMER_PERIOD = 1800 * time::MS;
const Duration SPINNER_PERIOD = 800 * time::MS;
const Duration DOTS_PERIOD = 1200 * time::MS;

<* Half the width of a shimmer's band of light, as a share of the text or box it crosses. *>
const float SHIMMER_BAND = 0.25;

// How far through `period` the frame time is, from 0 to 1.
fn float phase(Cx* cx, Duration period) @private => (float)((long)cx.frame_time() % (long)period) / (float)(long)period;

// How bright a shimmer is at `x` (0 to 1 along it) when its band is at `phase`: 1 in the band's middle, 0 outside.
fn float band_light(float x, float phase) @private {
	float center = -SHIMMER_BAND + phase * (1 + 2 * SHIMMER_BAND); // enters and leaves fully
	float k = math::max(0f, 1 - math::abs(x - center) / SHIMMER_BAND);
	return k * k * (3 - 2 * k);
}

<*
 Text with a band of light sweeping across it, as an agent shows "Thinking…": in `base` (the theme's muted text when
 zero), brightening to `highlight` (the theme's text when zero) in the band. `style` sets the rest, such as the size.
 Its entity renders again every frame while it is shown.
*>
fn void shimmer(Cx* cx, String text, Style style = { }, Color base = { }, Color highlight = { }) {
	Theme* t = cx.theme();
	if (!base.a) base = t.muted;
	if (!highlight.a) highlight = t.text;
	float at = phase(cx, SHIMMER_PERIOD);
	sz count = text.utf8_codepoints() ?: 1;
	List{TextRun} runs;
	runs.tinit();
	sz start = 0;
	for (sz i = 0; start < text.len; i++) {
		sz end = start + 1;
		while (end < text.len && (text[end] & 0xC0) == 0x80) end++; // the rest of a UTF-8 character
		float light = band_light(((float)i + 0.5f) / (float)count, at);
		runs.push({ .start = start, .end = end, .color = qbui::mix_color(base, highlight, light) });
		start = end;
	}
	style.color = base;
	cx.styled_text(text, runs.array_view(), style);
	cx.notify();
}

<*
 A placeholder box in the shape of content still loading, with a band of light sweeping across it. Give it a size
 with `style`, such as `{ .w = 240, .h = 12 }` for a line of text; its color comes from the theme. Its entity renders
 again every frame while it is shown.
*>
fn void skeleton(Cx* cx, Style style) {
	Theme* t = cx.theme();
	Color base = t.hover;
	Color light = t.border;
	float at = phase(cx, SHIMMER_PERIOD);
	float center = -SHIMMER_BAND + at * (1 + 2 * SHIMMER_BAND);
	GradientStop[3] stops;
	foreach (i, float offset : { -SHIMMER_BAND, 0, SHIMMER_BAND }) {
		float x = math::clamp(center + offset, 0f, 1f);
		stops[i] = { qbui::mix_color(base, light, band_light(x, at)), x };
	}
	style.bg = base;
	style.bg_gradient = qbui::linear_gradient(90, stops[..]);
	if (!style.rounded) style.rounded = t.radius.sm;
	cx.box(style);
	cx.notify();
}

<* What `spinner` draws: a turning arc, three quarters of a circle. *>
struct SpinnerArc {
	float turn; // how far it has turned, from 0 to 1
	float width; // of the stroke, in logical pixels
	Color color;
}

<* Draws a spinner's arc into a canvas as tall as it is wide. *>
fn void draw_spinner(Canvas* c, SpinnerArc arc) {
	float r = (c.width - arc.width) / 2;
	float start = arc.turn * 2 * (float)math::PI;
	c.arc(c.width / 2, c.height / 2, r, start, start + 1.5f * (float)math::PI);
	c.stroke(arc.color, arc.width);
}

<*
 A turning arc for a wait of unknown length, `size` logical pixels wide, in `color` (the theme's muted text when
 zero). Its entity renders again every frame while it is shown.
*>
fn void spinner(Cx* cx, float size = 16, Color color = { }) {
	if (!color.a) color = cx.theme().muted;
	SpinnerArc arc = { phase(cx, SPINNER_PERIOD), math::max(1.5f, size / 8), color };
	cx.canvas({ .w = size, .h = size }, &draw_spinner, arc);
	cx.notify();
}

<*
 Three dots that brighten one after another, as a reply is awaited, each `size` logical pixels wide, in `color` (the
 theme's muted text when zero). Its entity renders again every frame while it is shown.
*>
fn void pulse_dots(Cx* cx, float size = 6, Color color = { }) {
	if (!color.a) color = cx.theme().muted;
	float at = phase(cx, DOTS_PERIOD);
	cx.@div({ .flex = ROW, .gap = size * 0.6f, .align = CENTER }) {
		for (int i = 0; i < 3; i++) {
			float wave = math::sin(((at - i * 0.15f) * 2) * (float)math::PI);
			float light = 0.3f + 0.7f * math::max(0f, wave);
			cx.box({ .w = size, .h = size, .rounded = size / 2, .bg = color.alpha((char)(color.a * light)) });
		}
	};
	cx.notify();
}

<*
 A bar filled to `fraction` (0 to 1, clamped) of its width, such as a download's progress. `style` sizes and colors
 the track (as wide as its parent lets it grow and 4 logical pixels tall unless it sets `w` and `h`); the fill is in
 `color`, the theme's primary color when zero.
*>
fn void progress_bar(Cx* cx, float fraction, Style style = { }, Color color = { }) {
	Theme* t = cx.theme();
	fraction = math::clamp(fraction, 0f, 1f);
	if (!style.w && !style.grow) style.grow = 1;
	if (!style.h) style.h = 4;
	if (!style.bg.a) style.bg = t.hover;
	if (!style.rounded) style.rounded = style.h / 2;
	style.flex = ROW;
	cx.@div(style) {
		cx.box({ .grow = fraction, .rounded = style.rounded, .bg = color.a ? color : t.primary });
		cx.box({ .grow = 1 - fraction });
	};
}

<* What `progress_ring` draws: a circle and the share of it filled. *>
struct ProgressArc {
	float fraction;
	float width; // of the stroke, in logical pixels
	Color track;
	Color color;
}

<* Draws a progress ring into a canvas as tall as it is wide, filled clockwise from the top. *>
fn void draw_progress_ring(Canvas* c, ProgressArc ring) {
	float r = (c.width - ring.width) / 2;
	c.circle(c.width / 2, c.height / 2, r);
	c.stroke(ring.track, ring.width);
	if (ring.fraction <= 0) return;
	float top = -0.5f * (float)math::PI;
	c.begin_path();
	c.arc(c.width / 2, c.height / 2, r, top, top + ring.fraction * 2 * (float)math::PI);
	c.stroke(ring.color, ring.width);
}

<*
 A ring filled clockwise from the top to `fraction` (0 to 1, clamped), such as how much of a model's context is used,
 `size` logical pixels wide with a stroke `width` wide, in `color` (the theme's primary color when zero) over a track
 in the border color.
*>
fn void progress_ring(Cx* cx, float fraction, float size = 20, float width = 3, Color color = { }) {
	Theme* t = cx.theme();
	ProgressArc ring = { math::clamp(fraction, 0f, 1f), width, t.border, color.a ? color : t.primary };
	cx.canvas({ .w = size, .h = size }, &draw_progress_ring, ring);
}
