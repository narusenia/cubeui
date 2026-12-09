// A level meter and a waveform in the kit's look.
module qbui::kit;
import qbui, std::math;

alias LevelMeter = headless::LevelMeter;

<* What a meter's canvas draws: the meter, along its height when `vertical`, otherwise along its width. *>
struct MeterPaint {
	LevelMeter meter;
	bool vertical;
}

<* Draw a meter: the zones dim, lit up to the level, and a line at the peak. *>
fn void draw_meter(Canvas* c, MeterPaint p) {
	Theme* t = c.theme;
	LevelMeter* m = &p.meter;
	float length = p.vertical ? c.height : c.width;
	float lit = m.fraction(m.level) * length;
	float[3] starts = { 0, m.fraction(m.yellow) * length, m.fraction(m.red) * length };
	Color[3] colors = { t.success, t.warning, t.danger };
	for (int z = 0; z < 3; z++) {
		float from = starts[z];
		float to = z < 2 ? starts[z + 1] : length;
		meter_span(c, p.vertical, from, to, colors[z].alpha(50));
		if (lit > from) meter_span(c, p.vertical, from, math::min(lit, to), colors[z]);
	}
	float peak = m.fraction(m.peak) * length;
	if (peak > 0) meter_span(c, p.vertical, math::max(peak - 2, 0f), peak, colors[m.zone(m.peak)]);
}

// Fill `from` to `to` along the meter, counted from its bottom when vertical.
fn void meter_span(Canvas* c, bool vertical, float from, float to, Color color) @private {
	if (vertical) {
		c.rect(0, c.height - to, c.width, to - from, color);
	} else {
		c.rect(from, 0, to - from, c.height, color);
	}
}

<* A level meter showing `meter` in `style`, such as `{ .w = 8, .h = 120 }`; vertical unless `vertical` is false. *>
fn void level_meter_view(Cx* cx, LevelMeter meter, Style style, bool vertical = true) {
	style.clip = true;
	style.rounded = style.rounded ?: 2;
	cx.canvas(style, &draw_meter, (MeterPaint) { meter, vertical });
}

<* What a waveform's canvas draws: samples of -1 to 1 from `first`, `per_pixel` of them to a pixel column. *>
struct WavePaint {
	float[] samples; // the app's, alive until the frame is drawn
	double first;
	double per_pixel;
	Color color;
}

<* Draw a waveform: for each pixel column in view, a line from the lowest to the highest of its samples. *>
fn void draw_waveform(Canvas* c, WavePaint p) {
	if (p.per_pixel <= 0) return;
	// only the columns the canvas shows, which a long clip zoomed in has far fewer of than its width
	int from = (int)math::max(math::floor(c.clip.rect[0] - c.origin.x), 0.0f);
	int to = (int)math::min(math::ceil(c.clip.rect[0] + c.clip.rect[2] - c.origin.x), c.width);
	if (to <= from) return;
	float middle = c.height / 2;
	@pool() {
		float[2][] columns = mem::talloc_array(float[2], (sz)(to - from));
		headless::reduce_waveform(p.samples, p.first + from * p.per_pixel, p.per_pixel, columns);
		foreach (i, col : columns) {
			float top = middle - col[1] * middle;
			float height = math::max((col[1] - col[0]) * middle, 1f);
			c.rect((float)(from + i), top, 1, height, p.color);
		}
	};
}

<* A waveform of `samples` in `style`, `per_pixel` samples to a pixel from sample `first`, in `color`. *>
fn void waveform(Cx* cx, float[] samples, double per_pixel, Style style, double first = 0, Color color = { }) {
	if (!color.a) color = cx.theme().primary;
	cx.canvas(style, &draw_waveform, (WavePaint) { samples, first, per_pixel, color });
}
