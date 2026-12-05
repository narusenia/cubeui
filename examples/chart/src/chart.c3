module chart;
import cubeui, std::math;

const String[12] MONTHS = { "J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D" };

// Twelve monthly values, drawn as a line over a shaded area with a grid and labels.
struct Chart {
	String title;
	float[12] values;
}

fn void Chart.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	cx.@div({ .flex = COLUMN, .gap = t.space * 2, .p = t.space * 4, .bg = t.background }) {
		cx.text(self.title, { .font_size = t.font_size * 1.25f });
		cx.@div(
			{ .grow = 1, .p = t.space * 2, .bg = t.surface, .border = 1, .border_color = t.border, .rounded = t.radius }
		) {
			// the canvas has no theme of its own, so the render passes it along
			cx.canvas({ .grow = 1 }, &Chart.draw, *t);
		};
	};
}

const float LEFT = 32; // room for the value labels
const float BOTTOM = 20; // room for the month labels
const float TOP = 8;
const float RIGHT = 8;

fn void Chart.draw(&self, Canvas* c, Theme t) {
	float w = c.width - LEFT - RIGHT;
	float h = c.height - TOP - BOTTOM;
	if (w <= 0 || h <= 0) return;
	float label = t.font_size * 0.85f;

	float top = 0;
	foreach (v : self.values) top = math::max(top, v);
	top = math::ceil(top / 20) * 20; // grid lines every fifth of a round number

	for (int i = 0; i <= 4; i++) {
		float value = top * i / 4;
		float y = TOP + h - h * i / 4;
		c.rect(LEFT, y, w, 1, t.border);
		String text = string::tformat("%d", (int)value);
		c.text(text, LEFT - 6 - c.text_width(text, label), y - label * 0.7f, t.muted, label);
	}

	float step = w / (self.values.len - 1);
	foreach (i, v : self.values) {
		float x = LEFT + i * step;
		c.text(MONTHS[i], x - c.text_width(MONTHS[i], label) / 2, TOP + h + 4, t.muted, label);
	}

	// the shaded area: the line, then down to the axis and back
	c.begin_path();
	foreach (i, v : self.values) point(c, i == 0, LEFT + i * step, TOP + h - h * v / top);
	c.line_to(LEFT + w, TOP + h);
	c.line_to(LEFT, TOP + h);
	c.close();
	Color area = t.primary;
	area.a = 48;
	c.fill(area);

	c.begin_path();
	foreach (i, v : self.values) point(c, i == 0, LEFT + i * step, TOP + h - h * v / top);
	c.stroke(t.primary, 2);

	foreach (i, v : self.values) {
		float x = LEFT + i * step;
		float y = TOP + h - h * v / top;
		c.begin_path();
		c.arc(x, y, 3.5f, 0, 2 * (float)math::PI);
		c.close();
		c.fill(t.surface);
		c.stroke(t.primary, 2);
	}
}

macro void point(Canvas* c, bool first, float x, float y) {
	if (first) {
		c.move_to(x, y);
	} else {
		c.line_to(x, y);
	}
}
