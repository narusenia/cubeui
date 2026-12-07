// A slider: an entity holding a number between two bounds, set by dragging its thumb or with the arrow keys; its look
// is its skin's.
module qbui::kit::headless;
import qbui, qbui::entity, std::math, std::time;

<* The width of a slider's thumb unless its skin sets another, in logical pixels. *>
const float SLIDER_THUMB = 16;

<*
 A number from `min` to `max`, dragged along a track `width` logical pixels wide (0: as wide as its parent lets it
 grow), or moved by `step` with the arrow
 keys (a hundredth of the range when 0) and to its ends with Home and End. Make one with `slider`, create it as an
 entity, place it with `cx.view(handle)` and read `value` in render, which renders the view again when it changes. It
 draws what its `skin` draws: the styled kit's `slider()` gives it the kit's look.
*>
struct Slider {
	float value;
	float min, max;
	float step;
	float width;
	float thumb; // the thumb's width along the track, which pointer positions take into account
	SliderSkin skin; // renders it; null = nothing
	bool dragging;
	Measure track; // the slider's size from the last layout
	Kept changed; // sent when the user moves the value; see `kit::on_change`
}

<* A slider at `value`, from `min` to `max`, without a skin. *>
fn Slider slider(float value = 0, float min = 0, float max = 1, float step = 0, float width = 200) {
	Slider s = { .min = min, .max = max, .step = step, .width = width, .thumb = SLIDER_THUMB };
	s.set(value);
	return s;
}

<* Set the value, kept within the bounds and on a step when there is one. *>
fn void Slider.set(&self, float value) {
	value = math::clamp(value, self.min, self.max);
	if (self.step > 0) value = self.min + math::round((value - self.min) / self.step) * self.step;
	self.value = math::clamp(value, self.min, self.max);
}

<* How a slider renders: with `@slider_track` on its outer element. *>
alias SliderSkin = fn void(Slider* self, Cx* cx);

<* The width of the track, in logical pixels: the set one, or the one from the last layout. *>
fn float Slider.track_width(&self) => self.width ?: math::max(self.track.w, self.thumb + 1);

<* Where the value lies between `min` (0) and `max` (1). *>
fn float Slider.fraction(&self) => self.max > self.min ? (self.value - self.min) / (self.max - self.min) : 0;

<* How far the thumb's left edge is from the track's, in logical pixels. *>
fn float Slider.thumb_at(&self) => self.fraction() * (self.track_width() - self.thumb);

fn float key_step(Slider* self) @private => self.step > 0 ? self.step : (self.max - self.min) / 100;

<* Free the message it sends on a change. *>
fn void Slider.free(&self) => self.changed.free();

<* Move the value by `steps` steps of the arrow keys. *>
fn void Slider.nudge(&self, Cx* cx, int steps) => move_to(self, cx, self.value + steps * key_step(self));

<* Move the value to `min` (`to_end` false) or `max`. *>
fn void Slider.to_bound(&self, Cx* cx, bool to_end) => move_to(self, cx, to_end ? self.max : self.min);

// Set the value as the user moved it, and send the change.
fn void move_to(Slider* self, Cx* cx, float value) @private {
	float before = self.value;
	self.set(value);
	if (self.value != before) cx.send(self.changed);
}

<* Follow the pointer while the left button is held down on the slider. *>
fn void Slider.use_pointer(&self, Cx* cx, PointerEvent event) {
	if (event.kind == POINTER_DOWN && event.button == qbui::LEFT_BUTTON) self.dragging = true;
	bool held = self.dragging;
	if (event.kind == POINTER_UP && event.button == qbui::LEFT_BUTTON) self.dragging = false;
	if (!held) return cx.skip_render(); // other buttons, and a release of a press that began elsewhere
	float usable = math::max(self.track_width() - self.thumb, 1f);
	float t = math::clamp((event.x - self.thumb / 2) / usable, 0f, 1f);
	move_to(self, cx, self.min + t * (self.max - self.min)); // the press gave it the focus
}

fn void Slider.render(&self, Cx* cx) {
	if (self.skin) return self.skin(self, cx);
	cx.box();
}

<*
 The outer element of a slider's skin, with `style`: it takes the focus, follows the pointer while the left button is
 held down on it, and moves the value with the arrow keys, Home and End. Its width is the slider's `width`, or with 0
 as much as its parent lets it grow; the body gets how far the thumb's left edge is from the track's, in logical
 pixels. Call it from the slider's skin, which renders as the slider.
*>
macro void @slider_track(Cx* cx, Slider* slider, Style style; @body(float at)) {
	style.w = slider.width;
	style.grow = slider.width ? 0 : 1;
	style.measure = &slider.track;
	style.focusable = true;
	cx.@div(
		style,
		cx.on_pointer_down(&Slider.use_pointer),
		cx.on_pointer_move(&Slider.use_pointer),
		cx.on_pointer_up(&Slider.use_pointer),
		cx.on_key("left", &Slider.nudge, -1),
		cx.on_key("down", &Slider.nudge, -1),
		cx.on_key("right", &Slider.nudge, 1),
		cx.on_key("up", &Slider.nudge, 1),
		cx.on_key("home", &Slider.to_bound, false),
		cx.on_key("end", &Slider.to_bound, true)
	) {
		@body(slider.thumb_at());
	};
}
