// Charts in the kit's look: lines, areas, bars and pies with a grid, labels, a legend and the values under the pointer,
// and sparklines.
module qbui::kit;
import qbui, qbui::kit::headless, std::math;

alias ChartView = headless::ChartView;
alias ChartKind = headless::ChartKind;
alias ChartSeries = headless::ChartSeries;
alias ChartLook = headless::ChartLook;
alias ChartLookOf = headless::ChartLookOf;

<*
 A chart of `series` drawn as `kind` in the kit's look, `width` wide (0 fills its parent) and `height` high (0 takes
 the look's). Set `source` to a signal of series to draw what it holds.
*>
fn ChartView chart(
	ChartKind kind,
	ChartSeries[] series = { },
	String[] labels = { },
	float width = 0,
	float height = 0
) {
	ChartView c = headless::chart(kind, series, labels, width, height);
	c.skin = &chart_skin;
	return c;
}

<* The kit's look of a chart for the theme. *>
fn ChartLook chart_look(Theme* t) {
	return {
		.box = { .flex = COLUMN, .gap = t.space * 2 },
		.plot_h = 200,
		.axis_w = 40,
		.axis_h = 20,
		.pad = 8,
		.grid = t.border,
		.text = t.muted,
		.text_size = t.font_size.sm,
		.line = 2,
		.band_gap = 0.3f,
		.palette = {
			t.primary,
			t.success,
			t.warning,
			t.danger,
			qbui::rgb(0x8b5cf6),
			qbui::rgb(0x14b8a6),
			qbui::rgb(0xec4899),
			qbui::rgb(0x64748b),
		},
		.legend = { .flex = ROW, .wrap = true, .gap = t.space * 3, .align = CENTER },
		.tooltip = {
			.overlay = true,
			.flex = COLUMN,
			.gap = 2,
			.p = t.space * 2,
			.bg = t.popover,
			.border = 1,
			.border_color = t.border,
			.rounded = t.radius.sm,
			.shadow = { .y = 2, .blur = 8, .color = { 0, 0, 0, 50 } },
		},
		.tooltip_text = t.text,
	};
}

<* `v` in temp memory: whole without a point, else with one decimal. *>
fn String chart_number(double v) {
	if (math::abs(v - math::round(v)) < 1e-9) return string::tformat("%d", (long)math::round(v));
	return string::tformat("%.1f", v);
}

<* What the canvas of a chart draws. *>
struct ChartPaint {
	ChartView* chart;
	ChartSeries[] data;
	ChartLook look;
}

fn Color series_color(ChartLook* look, ChartSeries s, sz i) => s.color.a ? s.color : look.palette[i % look.palette.len];

<* Draw the series of a chart, its grid and labels, and remember where the plot lies for the pointer. *>
fn void draw_chart(Canvas* c, ChartPaint p) {
	ChartView* chart = p.chart;
	ChartLook* look = &p.look;
	if (chart.kind == PIE) {
		draw_pie(c, p);
		return;
	}
	float[4] plot = chart.plot();
	float x0 = plot[0];
	float y0 = plot[1];
	float w = plot[2];
	float h = plot[3];
	if (w <= 0 || h <= 0) return;

	double[2] range = headless::chart_range(p.data);
	headless::ChartTicks ticks = headless::chart_ticks(range[0], range[1]);
	double low = ticks.start;
	double high = ticks.start + ticks.step * ticks.count;
	for (int i = 0; i <= ticks.count; i++) {
		double value = low + ticks.step * i;
		float y = y0 + h - (float)((value - low) / (high - low)) * h;
		c.rect(x0, y, w, 1, look.grid);
		String text = chart_number(value);
		c.text(text, x0 - 6 - c.text_width(text, look.text_size), y - look.text_size * 0.7f, look.text, look.text_size);
	}
	sz n = headless::chart_points(p.data);
	foreach (i, label : chart.labels) {
		if (i >= n) break;
		float x = x0 + headless::chart_x(chart.kind, i, n, w);
		float lw = c.text_width(label, look.text_size);
		float lx = math::clamp(x - lw / 2, 0f, math::max(c.width - lw, 0f)); // the end labels stay in the canvas
		c.text(label, lx, y0 + h + 4, look.text, look.text_size);
	}
	float zero = y0 + h - (float)((0 - low) / (high - low)) * h;
	if (chart.hover && chart.kind != BAR) {
		float x = x0 + headless::chart_x(chart.kind, (sz)chart.hover - 1, n, w);
		c.rect(x, y0, 1, h, look.text.alpha(90)); // the line the tooltip reads from
	}

	foreach (si, s : p.data) {
		Color color = series_color(look, s, si);
		if (chart.kind == BAR) {
			float band = w / (float)math::max(n, (sz)1);
			float bar = band * (1 - look.band_gap) / (float)math::max(p.data.len, (sz)1);
			foreach (i, v : s.values) {
				float x = x0 + band * i + band * look.band_gap / 2 + bar * si;
				float y = y0 + h - (float)((v - low) / (high - low)) * h;
				bool lit = chart.hover == i + 1;
				c.rect(x, math::min(y, zero), bar, math::abs(zero - y), lit ? color : color.alpha(200), 2);
			}
			continue;
		}
		if (chart.kind == AREA) {
			c.begin_path();
			foreach (i, v : s.values) c.line_to(
				x0 + headless::chart_x(LINE, i, n, w),
				y0 + h - (float)((v - low) / (high - low)) * h
			);
			c.line_to(x0 + headless::chart_x(LINE, s.values.len - 1, n, w), zero);
			c.line_to(x0 + headless::chart_x(LINE, 0, n, w), zero);
			c.close();
			c.fill(color.alpha(48));
		}
		c.begin_path();
		foreach (i, v : s.values) c.line_to(
			x0 + headless::chart_x(LINE, i, n, w),
			y0 + h - (float)((v - low) / (high - low)) * h
		);
		c.stroke(color, look.line);
		if (chart.hover && (sz)chart.hover - 1 < s.values.len) {
			sz i = (sz)chart.hover - 1;
			c.begin_path();
			c.circle(
				x0 + headless::chart_x(LINE, i, n, w),
				y0 + h - (float)((s.values[i] - low) / (high - low)) * h,
				4
			);
			c.fill(color);
		}
	}
}

fn void draw_pie(Canvas* c, ChartPaint p) {
	ChartView* chart = p.chart;
	float[4] plot = chart.plot();
	float size = plot[2];
	if (!p.data.len || size <= 0) return;
	double[] values = p.data[0].values;
	double total = 0;
	foreach (v : values) total += math::max(v, 0.0);
	if (total <= 0) return;
	float cx = plot[0] + size / 2;
	float cy = plot[1] + size / 2;
	float r = size / 2;
	float start = (float)-math::PI / 2; // from straight up, clockwise
	foreach (i, v : values) {
		float sweep = (float)(math::max(v, 0.0) / total * math::PI * 2);
		bool lit = chart.hover == i + 1;
		float out = lit ? 4 : 0;
		float mid = start + sweep / 2;
		float ox = math::cos(mid) * out;
		float oy = math::sin(mid) * out;
		c.begin_path();
		c.move_to(cx + ox, cy + oy);
		c.arc(cx + ox, cy + oy, r - 4, start, start + sweep);
		c.close();
		c.fill(p.look.palette[i % p.look.palette.len]);
		start += sweep;
	}
}

<* Draw a chart in its `look_of`, or in `chart_look` of the theme. *>
fn void chart_skin(ChartView* self, Cx* cx) {
	Theme* t = cx.theme();
	ChartLook look = self.look_of ? self.look_of(t) : chart_look(t);
	ChartSeries[] data = self.data(cx);
	sz most = self.kind == PIE ? (data.len ? data[0].values.len : 0) : headless::chart_points(data);
	if (self.hover > most) self.hover = 0; // the data shrank under a still pointer
	Style box = look.box;
	box.w = self.width;
	box.grow = self.width ? 0 : 1;
	cx.@div(box) {
		Style area = { .h = self.height ?: look.plot_h, .flex = ROW };
		float[4] insets = self.kind == PIE ? { look.pad, look.pad, look.pad, look.pad }
			: { look.axis_w, look.pad, look.pad, look.axis_h };
		headless::@chart_area(cx, self, area, insets) {
			cx.canvas({ .grow = 1, .h = area.h }, &draw_chart, (ChartPaint) { self, data, look });
			if (self.hover) chart_tooltip(cx, self, data, &look);
		};
		cx.@div(look.legend) {
			if (self.kind == PIE) {
				if (data.len) foreach (i, label : self.labels) legend_item(
					cx,
					label,
					look.palette[i % look.palette.len],
					&look
				);
			} else {
				foreach (i, s : data) if (s.name.len) legend_item(cx, s.name, series_color(&look, s, i), &look);
			}
		};
	};
}

fn void legend_item(Cx* cx, String name, Color color, ChartLook* look) {
	cx.@div({ .flex = ROW, .gap = 6, .align = CENTER }) {
		cx.box({ .w = 10, .h = 10, .rounded = 2, .bg = color });
		cx.text(name, { .color = look.text, .font_size = look.text_size, .nowrap = true });
	};
}

<* The values under the pointer, beside where they are drawn. *>
fn void chart_tooltip(Cx* cx, ChartView* self, ChartSeries[] data, ChartLook* look) {
	sz i = (sz)self.hover - 1;
	float[4] plot = self.plot();
	Style tip = look.tooltip;
	if (self.kind == PIE) {
		tip.x = plot[0] + plot[2] / 2 + 8;
		tip.y = plot[1] + 8;
	} else {
		float x = plot[0] + headless::chart_x(self.kind, i, headless::chart_points(data), plot[2]);
		tip.x = x > plot[0] + plot[2] / 2 ? x - 130 : x + 10; // away from the right edge
		tip.y = plot[1];
	}
	cx.@div(tip) {
		if (i < self.labels.len) cx.text(
			self.labels[i],
			{ .color = look.text, .font_size = look.text_size, .nowrap = true }
		);
		if (self.kind == PIE) {
			if (data.len && i < data[0].values.len) {
				cx.text(chart_number(data[0].values[i]), { .color = look.tooltip_text, .nowrap = true });
			}
		} else {
			foreach (si, s : data) {
				if (i >= s.values.len) continue;
				cx.@div({ .flex = ROW, .gap = 6, .align = CENTER }) {
					cx.box({ .w = 8, .h = 8, .rounded = 4, .bg = series_color(look, s, si) });
					String line = s.name.len ? string::tformat("%s  %s", s.name, chart_number(s.values[i]))
						: chart_number(s.values[i]);
					cx.text(line, { .color = look.tooltip_text, .nowrap = true });
				};
			}
		}
	};
}

<* What the canvas of a sparkline draws. *>
struct SparkPaint {
	double[] values;
	Color color;
}

fn void draw_sparkline(Canvas* c, SparkPaint p) {
	if (p.values.len < 2) return;
	double low = p.values[0];
	double high = p.values[0];
	foreach (v : p.values) {
		low = math::min(low, v);
		high = math::max(high, v);
	}
	if (high <= low) high = low + 1;
	float h = c.height - 2;
	c.begin_path();
	foreach (i, v : p.values) c.line_to(
		c.width * (float)i / (float)(p.values.len - 1),
		1 + h - (float)((v - low) / (high - low)) * h
	);
	c.stroke(p.color, 1.5f);
}

<* A small line of `values` without axes, as in a table cell: `kit::sparkline(cx, visits, { .w = 80, .h = 20 })`. *>
fn void sparkline(Cx* cx, double[] values, Style style = { .w = 80, .h = 20 }, Color color = { }) {
	double[] kept = alloc::clone_slice(cx.elements, values); // drawn after the render's memory is gone
	cx.canvas(style, &draw_sparkline, (SparkPaint) { kept, color.a ? color : cx.theme().primary });
}
