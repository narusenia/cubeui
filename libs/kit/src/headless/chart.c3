// Charts: series of numbers drawn as lines, areas, bars or a pie, with the value under the pointer; their look is
// their skin's.
module qbui::kit::headless;
import qbui, qbui::entity, std::math;

<* How a chart draws its series. *>
enum ChartKind : char {
	LINE,
	AREA, // a line with the area under it filled
	BAR, // the series side by side in each band
	PIE, // the first series, one slice per value
}

<* One series: its name for the legend, its values, and its color; a zero color takes the look's palette. *>
struct ChartSeries {
	String name;
	double[] values;
	Color color;
}

<* Round values for an axis: `count` steps of `step` from `start`. *>
struct ChartTicks {
	double start;
	double step;
	int count;
}

<* At most about `most` round steps (1, 2 or 5 times a power of ten) that cover `low` to `high`. *>
fn ChartTicks chart_ticks(double low, double high, int most = 5) {
	if (high <= low) high = low + 1;
	double raw = (high - low) / math::max(most, 1);
	double power = math::pow(10.0, math::floor(math::log10(raw)));
	double step = power * 10;
	foreach (m : (double[3]) { 1, 2, 5 }) {
		if (m * power >= raw) {
			step = m * power;
			break;
		}
	}
	double start = math::floor(low / step) * step;
	double end = math::ceil(high / step) * step;
	return { start, step, (int)math::round((end - start) / step) };
}

<* How a chart draws, made by a `ChartLookOf` on each render. *>
struct ChartLook {
	Style box; // around the plot and the legend
	float plot_h; // the plot's height when the chart has none
	float axis_w; // room on the left for the values
	float axis_h; // room below for the labels
	float pad; // room above and on the right
	Color grid;
	Color text;
	float text_size;
	float line; // the width of lines
	float band_gap; // the part of each band bars leave empty, 0 to 1
	Color[8] palette; // series without a color of their own, in order
	Style legend; // the row of names under the plot
	Style tooltip; // the box with the values under the pointer
	Color tooltip_text;
}

<* The look of a chart for the theme. *>
alias ChartLookOf = fn ChartLook(Theme* theme);

<* How a chart renders: with `@chart_area` around its plot. *>
alias ChartSkin = fn void(ChartView* self, Cx* cx);

<*
 A chart of `series`, or of the series in `source` when it is set, so that setting the signal draws it again, with a
 label for each value. Make one with `chart`, create it as an entity and place it with `cx.view(handle)`. `hover` is
 one more than the index of the value under the pointer (for a pie, the slice), 0 when none.
*>
struct ChartView {
	ChartKind kind;
	ChartSeries[] series;
	Signal{ChartSeries[]} source; // read instead of `series` when made
	String[] labels;
	float width, height; // 0 = fill the parent, the look's height
	int hover;
	Measure area; // where `@chart_area` was laid out
	float[4] insets; // the room the skin leaves around the plot in the area: left, top, right, bottom
	ChartSkin skin; // renders it; null = nothing
	ChartLookOf look_of; // the look the styled kit's skin draws in; null = `kit::chart_look`
	bool owned; // `series` and `labels` are copies in the heap, freed with the chart: replace them with `chart`
}

<*
 A chart of `series` drawn as `kind`, without a skin. It keeps copies of `series` (names and values) and `labels` in
 the heap, freed when its entity is released, so they may come from temporaries.
*>
fn ChartView chart(
	ChartKind kind,
	ChartSeries[] series = { },
	String[] labels = { },
	float width = 0,
	float height = 0
) {
	ChartView c = { .kind = kind, .width = width, .height = height, .owned = true };
	c.series = alloc::new_array(mem, ChartSeries, series.len);
	foreach (i, one : series) {
		c.series[i] = { .name = one.name.copy(mem), .values = alloc::clone_slice(mem, one.values), .color = one.color };
	}
	c.labels = alloc::new_array(mem, String, labels.len);
	foreach (i, label : labels) c.labels[i] = label.copy(mem);
	return c;
}

<* Free the copies `chart` made; a chart built as a literal frees nothing. *>
fn void ChartView.free(&self) {
	if (!self.owned) return;
	foreach (&one : self.series) {
		one.name.free(mem);
		alloc::free(mem, one.values.ptr);
	}
	alloc::free(mem, self.series.ptr);
	foreach (&label : self.labels) label.free(mem);
	alloc::free(mem, self.labels.ptr);
	self.owned = false;
}

fn void ChartView.render(&self, Cx* cx) {
	if (self.skin) self.skin(self, cx);
}

<* The series to draw: those of `source` when it is set, read so the view follows it, else `series`. *>
fn ChartSeries[] ChartView.data(&self, Cx* cx) => self.source.generation ? self.source.get(cx) : self.series;

<* How many values the longest series has. *>
fn sz chart_points(ChartSeries[] data) {
	sz n = 0;
	foreach (s : data) n = math::max(n, s.values.len);
	return n;
}

<* The lowest and highest values, with 0 among them so bars and areas stand on the axis. *>
fn double[2] chart_range(ChartSeries[] data) {
	double low = 0;
	double high = 0;
	foreach (s : data) foreach (v : s.values) {
		low = math::min(low, v);
		high = math::max(high, v);
	}
	return { low, high };
}

<* Where value `i` of `n` lies across a plot `width` wide: a point for lines, the middle of a band for bars. *>
fn float chart_x(ChartKind kind, sz i, sz n, float width) {
	if (kind == BAR) return width * ((float)i + 0.5f) / (float)math::max(n, (sz)1);
	if (n <= 1) return width / 2;
	return width * (float)i / (float)(n - 1);
}

<* The index of the value nearest `x` across a plot `width` wide, or -1 outside it. *>
fn int chart_index_at(ChartKind kind, float x, sz n, float width) {
	if (n == 0 || width <= 0 || x < 0 || x > width) return -1;
	if (kind == BAR) return (int)math::min((float)(n - 1), math::floor(x / width * (float)n));
	if (n == 1) return 0;
	return (int)math::round(x / width * (float)(n - 1));
}

<* The slice of a pie of `values` at angle `angle` (radians clockwise from straight up), or -1. *>
fn int chart_slice_at(double[] values, float angle) {
	double total = 0;
	foreach (v : values) total += math::max(v, 0.0);
	if (total <= 0) return -1;
	double at = angle / (math::PI * 2) * total;
	foreach (i, v : values) {
		at -= math::max(v, 0.0);
		if (at < 0) return (int)i;
	}
	return (int)values.len - 1;
}

<* Where the plot lies in the area: x, y, width and height; for a pie, the square its circle fills. *>
fn float[4] ChartView.plot(&self) {
	float w = self.area.w - self.insets[0] - self.insets[2];
	float h = self.area.h - self.insets[1] - self.insets[3];
	if (self.kind != PIE) return { self.insets[0], self.insets[1], w, h };
	float size = math::max(math::min(w, h), 0f);
	return { self.insets[0] + (w - size) / 2, self.insets[1] + (h - size) / 2, size, size };
}

<* Follow the pointer over the chart's area: `hover` becomes the value or slice under it. *>
fn void ChartView.use_pointer(&self, Cx* cx, PointerEvent e) {
	float[4] plot = self.plot();
	float x = e.x - plot[0];
	float y = e.y - plot[1];
	int index = -1;
	ChartSeries[] data = self.data(cx);
	if (self.kind == PIE) {
		if (data.len) {
			float r = plot[2] / 2;
			float dx = x - r;
			float dy = y - r;
			if (dx * dx + dy * dy <= r * r) {
				float angle = math::atan2(dx, -dy);
				if (angle < 0) angle += (float)math::PI * 2;
				index = chart_slice_at(data[0].values, angle);
			}
		}
	} else if (y >= 0 && y <= plot[3]) {
		index = chart_index_at(self.kind, x, chart_points(data), plot[2]);
	}
	if (index + 1 == self.hover) return cx.skip_render();
	self.hover = index + 1;
}

<* Forget the value under the pointer when it leaves. *>
fn void ChartView.left(&self, Cx* cx, bool over) {
	if (over || !self.hover) return cx.skip_render();
	self.hover = 0;
}

<*
 The chart's area, which follows the pointer; the body draws the plot in it, leaving `insets` (left, top, right,
 bottom) around it for labels.
*>
macro void @chart_area(Cx* cx, ChartView* chart, Style style, float[4] insets; @body()) {
	chart.insets = insets;
	style.measure = &chart.area;
	cx.@div(style, cx.on_pointer_move(&ChartView.use_pointer), cx.on_hover(&ChartView.left)) {
		@body();
	};
}
