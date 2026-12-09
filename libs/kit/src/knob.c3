// A range slider and a knob in the kit's look.
module qbui::kit;
import qbui, qbui::kit::headless, std::math;

<* Two numbers between two bounds; see `kit::headless::RangeSlider`. *>
alias RangeSlider = headless::RangeSlider;

<* A number on a knob; see `kit::headless::Knob`. *>
alias Knob = headless::Knob;

<* A range slider from `low` to `high` within `min` to `max`, in the kit's look of a slider. *>
fn RangeSlider range_slider(
	float low = 0,
	float high = 1,
	float min = 0,
	float max = 1,
	float step = 0,
	float width = 200
) {
	RangeSlider s = headless::range_slider(low, high, min, max, step, width);
	s.skin = &range_slider_skin;
	return s;
}

<*
 Draws a range slider in `slider_look` of the theme: the rail filled between the thumbs, and a ring in the focus color
 around the thumb the keys move while it has the focus.
*>
fn void range_slider_skin(RangeSlider* self, Cx* cx) {
	Theme* t = cx.theme();
	SliderLook look = slider_look(t);
	Style track = look.track;
	track.h = self.thumb + 4;
	bool focused = cx.has_focus();
	headless::@range_track(cx, self, track ; float low_at, float high_at) {
		low_at -= track.border; // from the outer edge; the focus border insets the children
		high_at -= track.border;
		Style rail = look.rail;
		rail.w = self.track_width() - track.border * 2;
		rail.overlay = true; // under the thumbs
		rail.flex = ROW;
		cx.@div(rail) {
			Style fill = look.fill;
			fill.overlay = true;
			fill.x = low_at + self.thumb / 2;
			fill.w = math::max(0f, high_at - low_at);
			cx.box(fill);
		};
		foreach (i, at : (float[2]) { low_at, high_at }) {
			Style thumb = look.thumb;
			thumb.overlay = true;
			thumb.w = self.thumb;
			thumb.h = self.thumb;
			thumb.x = at;
			thumb.rounded = thumb.rounded ?: self.thumb / 2;
			if (focused && (i == 1) == self.high_active) thumb.border_color = t.focus;
			cx.box(thumb);
		}
	};
}

<* A knob at `value` from `min` to `max`, in the kit's look. *>
fn Knob knob(float value = 0, float min = 0, float max = 1, float step = 0, float size = 40, bool around = false) {
	Knob k = headless::knob(value, min, max, step, size, around);
	k.skin = &knob_skin;
	return k;
}

<* What a knob's canvas draws: where it points, and in which colors. *>
struct KnobPaint {
	float angle; // from straight up, clockwise, in radians
	Color rail, fill, face, mark;
}

<* Draw a knob: a rail around it, filled from the start of its sweep to its value, a face and a mark that points. *>
fn void draw_knob(Canvas* c, KnobPaint p) {
	float middle = c.width / 2;
	float ring = middle - 3;
	float up = -(float)math::PI / 2; // the canvas measures angles from the right, clockwise
	c.begin_path();
	c.arc(middle, middle, ring, up - headless::KNOB_SWEEP, up + headless::KNOB_SWEEP);
	c.stroke(p.rail, 3);
	if (p.angle > -headless::KNOB_SWEEP) {
		c.begin_path();
		c.arc(middle, middle, ring, up - headless::KNOB_SWEEP, up + p.angle);
		c.stroke(p.fill, 3);
	}
	float face = ring - 5;
	c.begin_path();
	c.circle(middle, middle, face);
	c.fill(p.face);
	float a = up + p.angle;
	c.begin_path();
	c.move_to(middle + math::cos(a) * face * 0.35f, middle + math::sin(a) * face * 0.35f);
	c.line_to(middle + math::cos(a) * face * 0.9f, middle + math::sin(a) * face * 0.9f);
	c.stroke(p.mark, 2);
}

<* Draws a knob in the theme's colors, with a ring in the focus color while it has the focus. *>
fn void knob_skin(Knob* self, Cx* cx) {
	Theme* t = cx.theme();
	Style area = { .rounded = self.size / 2, .border = 1, .border_color = { }, .cursor = NS_RESIZE };
	area.focused = { .border_color = t.focus };
	headless::@knob_area(cx, self, area) {
		KnobPaint paint = { self.angle(), t.border, t.primary, t.surface, t.text };
		cx.canvas({ .grow = 1 }, &draw_knob, paint);
	};
}
