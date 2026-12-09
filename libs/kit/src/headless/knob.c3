// A knob: an entity holding a number between two bounds, turned by dragging up and down or around it, or with the
// arrow keys; its look is its skin's.
module qbui::kit::headless;
import qbui, qbui::entity, std::math;

<* How far a knob turns each way from straight up, in radians: three quarters of a circle in all. *>
const float KNOB_SWEEP = (float)(math::PI * 0.75);

<* How many logical pixels of a drag up or down take a knob across its whole range. *>
const float KNOB_TRAVEL = 200;

<*
 A number from `min` to `max` on a knob `size` logical pixels wide. A drag up turns it up and down turns it down,
 `KNOB_TRAVEL` pixels for the whole range and a tenth as fast with Shift; with `around` the knob points at the pointer
 instead. A double click sets it to `default_value`. The arrow keys move it by `step` (a hundredth of the range when
 0) and Home and End to its ends, as on a slider. Make one with `knob`, create it as an entity and place it with
 `cx.view(handle)`. It draws what its `skin` draws.
*>
struct Knob {
	float value;
	float min, max;
	float step;
	float default_value;
	float size;
	bool around; // a drag turns it to point at the pointer
	bool dragging;
	float last_y; // the pointer during a drag up and down
	float exact; // the value a drag has reached before snapping to a step
	KnobSkin skin; // renders it; null = nothing
	Kept changed; // sent when the user moves the value; see `on_change`
}

<* How a knob renders: with `@knob_area` on its outer element. *>
alias KnobSkin = fn void(Knob* self, Cx* cx);

<* Send the message of `on` when the user moves the value. *>
fn void entity::Handle{Knob}.on_change(self, Cx* cx, On on) => cx.keep(&self.peek(cx)!!.changed, on);

<* A knob at `value` from `min` to `max` that a double click sets back to `value`, without a skin. *>
fn Knob knob(float value = 0, float min = 0, float max = 1, float step = 0, float size = 40, bool around = false) {
	Knob k = { .min = min, .max = max, .step = step, .size = size, .around = around };
	k.set(value);
	k.default_value = k.value;
	return k;
}

<* Set the value, kept within the bounds and on a step when there is one. *>
fn void Knob.set(&self, float value) {
	value = math::clamp(value, self.min, self.max);
	if (self.step > 0) value = self.min + math::round((value - self.min) / self.step) * self.step;
	self.value = math::clamp(value, self.min, self.max);
}

<* Free the message it sends on a change. *>
fn void Knob.free(&self) => self.changed.free();

<* The knob's angle from straight up, clockwise, in radians: from `-KNOB_SWEEP` at `min` to `KNOB_SWEEP` at `max`. *>
fn float Knob.angle(&self) {
	float f = self.max > self.min ? (self.value - self.min) / (self.max - self.min) : 0;
	return (f * 2 - 1) * KNOB_SWEEP;
}

// Set the value as the user moved it, and send the change.
fn void knob_move(Knob* self, Cx* cx, float value) @private {
	float before = self.value;
	self.set(value);
	if (self.value != before) return cx.send(self.changed);
	cx.skip_render();
}

<* Move the value by `steps` steps of the arrow keys. *>
fn void Knob.nudge(&self, Cx* cx, int steps) {
	float step = self.step > 0 ? self.step : (self.max - self.min) / 100;
	knob_move(self, cx, self.value + steps * step);
}

<* Move the value to `min` (`to_end` false) or `max`. *>
fn void Knob.to_bound(&self, Cx* cx, bool to_end) => knob_move(self, cx, to_end ? self.max : self.min);

<* Set the value back to `default_value`, as a double click does. *>
fn void Knob.reset(&self, Cx* cx) => knob_move(self, cx, self.default_value);

// The value whose angle points from the knob's middle at `x`, `y`; the gap at the bottom goes to the nearer end.
fn float value_toward(Knob* self, float x, float y) @private {
	float dx = x - self.size / 2;
	float dy = self.size / 2 - y;
	float angle = (float)math::atan2((double)dx, (double)dy); // from straight up, clockwise
	float f = (math::clamp(angle, -KNOB_SWEEP, KNOB_SWEEP) / KNOB_SWEEP + 1) / 2;
	return self.min + f * (self.max - self.min);
}

<* Turn the knob while the left button is held down on it, and set it back to its default at a double click. *>
fn void Knob.use_pointer(&self, Cx* cx, PointerEvent event) {
	switch (event.kind) {
		case POINTER_DOWN:
			if (event.button != qbui::LEFT_BUTTON) return cx.propagate();
			if (event.clicks == 2) return self.reset(cx);
			self.dragging = true;
			self.last_y = event.y;
			self.exact = self.value;
			if (self.around) knob_move(self, cx, value_toward(self, event.x, event.y));
		case POINTER_MOVE:
			if (!self.dragging) return cx.skip_render();
			if (self.around) return knob_move(self, cx, value_toward(self, event.x, event.y));
			float per_pixel = (self.max - self.min) / KNOB_TRAVEL * (event.mods.shift ? 0.1f : 1);
			self.exact = math::clamp(self.exact + (self.last_y - event.y) * per_pixel, self.min, self.max);
			self.last_y = event.y;
			knob_move(self, cx, self.exact);
		case POINTER_UP:
			if (!self.dragging) return cx.skip_render();
			self.dragging = false;
		default:
	}
}

fn void Knob.render(&self, Cx* cx) {
	if (self.skin) return self.skin(self, cx);
	cx.box();
}

<*
 The outer element of a knob's skin, with `style`, `size` pixels square: it takes the focus, turns the knob with the
 pointer, sets it back to its default at a double click, and moves it with the arrow keys, Home and End.
*>
macro void @knob_area(Cx* cx, Knob* knob, Style style; @body()) {
	style.w = knob.size;
	style.h = knob.size;
	style.focusable = true;
	cx.@div(
		style,
		cx.on_pointer_down(&Knob.use_pointer),
		cx.on_pointer_move(&Knob.use_pointer),
		cx.on_pointer_up(&Knob.use_pointer),
		cx.on_key("left", &Knob.nudge, -1),
		cx.on_key("down", &Knob.nudge, -1),
		cx.on_key("right", &Knob.nudge, 1),
		cx.on_key("up", &Knob.nudge, 1),
		cx.on_key("home", &Knob.to_bound, false),
		cx.on_key("end", &Knob.to_bound, true)
	) {
		@body();
	};
}
