// A range slider: an entity holding two numbers between two bounds, such as in and out points, set by dragging its
// two thumbs, which cannot cross, or with the arrow keys; its look is its skin's.
module qbui::kit::headless;
import qbui, qbui::entity, std::math;

<*
 A range from `low` to `high` within `min` to `max`, dragged by two thumbs along a track `width` logical pixels wide
 (0: as wide as its parent lets it grow). A press takes the nearer thumb, which the arrow keys then move by `step`
 (a hundredth of the range when 0), and Home and End to the nearest it can go. Make one with `range_slider`, create it
 as an entity and place it with `cx.view(handle)`. It draws what its `skin` draws.
*>
struct RangeSlider {
	float low, high;
	float min, max;
	float step;
	float width;
	float thumb; // the thumbs' width along the track
	bool high_active; // the arrow keys move the high thumb; otherwise the low one
	bool dragging;
	Measure track; // the slider's size from the last layout
	RangeSliderSkin skin; // renders it; null = nothing
	Kept changed; // sent when the user moves either end; see `on_change`
}

<* How a range slider renders: with `@range_track` on its outer element. *>
alias RangeSliderSkin = fn void(RangeSlider* self, Cx* cx);

<* Send the message of `on` when the user moves either end of the range. *>
fn void entity::Handle{RangeSlider}.on_change(self, Cx* cx, On on) => cx.keep(&self.peek(cx)!!.changed, on);

<* A range slider from `low` to `high` within `min` to `max`, without a skin. *>
fn RangeSlider range_slider(
	float low = 0,
	float high = 1,
	float min = 0,
	float max = 1,
	float step = 0,
	float width = 200
) {
	RangeSlider s = { .min = min, .max = max, .step = step, .width = width, .thumb = SLIDER_THUMB };
	s.set(low, high);
	return s;
}

fn float on_step(RangeSlider* self, float value) @private {
	value = math::clamp(value, self.min, self.max);
	if (self.step > 0) value = self.min + math::round((value - self.min) / self.step) * self.step;
	return math::clamp(value, self.min, self.max);
}

<* Set both ends, kept within the bounds, on a step when there is one, and in order. *>
fn void RangeSlider.set(&self, float low, float high) {
	self.low = on_step(self, math::min(low, high));
	self.high = on_step(self, math::max(low, high));
}

<* Set the low end, kept between `min` and the high end. *>
fn void RangeSlider.set_low(&self, float value) => self.low = math::min(on_step(self, value), self.high);

<* Set the high end, kept between the low end and `max`. *>
fn void RangeSlider.set_high(&self, float value) => self.high = math::max(on_step(self, value), self.low);

<* Free the message it sends on a change. *>
fn void RangeSlider.free(&self) => self.changed.free();

<* The width of the track, in logical pixels: the set one, or the one from the last layout. *>
fn float RangeSlider.track_width(&self) => self.width ?: math::max(self.track.w, self.thumb * 2 + 1);

<* How far the left edge of the thumb at `value` is from the track's, in logical pixels. *>
fn float RangeSlider.thumb_at(&self, float value) {
	float f = self.max > self.min ? (value - self.min) / (self.max - self.min) : 0;
	return f * (self.track_width() - self.thumb);
}

// Move the active end to `value`, as the user did, and send the change.
fn void range_move(RangeSlider* self, Cx* cx, float value) @private {
	float[2] before = { self.low, self.high };
	if (self.high_active) {
		self.set_high(value);
	} else {
		self.set_low(value);
	}
	if (self.low != before[0] || self.high != before[1]) return cx.send(self.changed);
	cx.skip_render();
}

<* Move the active end by `steps` steps of the arrow keys. *>
fn void RangeSlider.nudge(&self, Cx* cx, int steps) {
	float step = self.step > 0 ? self.step : (self.max - self.min) / 100;
	range_move(self, cx, (self.high_active ? self.high : self.low) + steps * step);
}

<* Move the active end as far toward `min` (`to_end` false) or `max` as it can go. *>
fn void RangeSlider.to_bound(&self, Cx* cx, bool to_end) => range_move(self, cx, to_end ? self.max : self.min);

<*
 Take the nearer thumb at a left press, the high one when both are as near and the press is past them, and follow the
 pointer with it while the button is held.
*>
fn void RangeSlider.use_pointer(&self, Cx* cx, PointerEvent event) {
	float usable = math::max(self.track_width() - self.thumb, 1f);
	float value = self.min + math::clamp((event.x - self.thumb / 2) / usable, 0f, 1f) * (self.max - self.min);
	switch (event.kind) {
		case POINTER_DOWN:
			if (event.button != qbui::LEFT_BUTTON) return cx.propagate();
			float to_low = math::abs(value - self.low);
			float to_high = math::abs(value - self.high);
			self.high_active = to_high < to_low || (to_high == to_low && value > self.high);
			self.dragging = true;
			range_move(self, cx, value);
		case POINTER_MOVE:
			if (!self.dragging) return cx.skip_render();
			range_move(self, cx, value);
		case POINTER_UP:
			if (!self.dragging) return cx.skip_render();
			self.dragging = false;
		default:
	}
}

fn void RangeSlider.render(&self, Cx* cx) {
	if (self.skin) return self.skin(self, cx);
	cx.box();
}

<*
 The outer element of a range slider's skin, with `style`: it takes the focus, follows the pointer with a thumb while
 the left button is held down on it, and moves the active end with the arrow keys, Home and End. The body gets how far
 the thumbs' left edges are from the track's, in logical pixels.
*>
macro void @range_track(Cx* cx, RangeSlider* slider, Style style; @body(float low_at, float high_at)) {
	style.w = slider.width;
	style.grow = slider.width ? 0 : 1;
	style.measure = &slider.track;
	style.focusable = true;
	cx.@div(
		style,
		cx.on_pointer_down(&RangeSlider.use_pointer),
		cx.on_pointer_move(&RangeSlider.use_pointer),
		cx.on_pointer_up(&RangeSlider.use_pointer),
		cx.on_key("left", &RangeSlider.nudge, -1),
		cx.on_key("down", &RangeSlider.nudge, -1),
		cx.on_key("right", &RangeSlider.nudge, 1),
		cx.on_key("up", &RangeSlider.nudge, 1),
		cx.on_key("home", &RangeSlider.to_bound, false),
		cx.on_key("end", &RangeSlider.to_bound, true)
	) {
		@body(slider.thumb_at(slider.low), slider.thumb_at(slider.high));
	};
}
