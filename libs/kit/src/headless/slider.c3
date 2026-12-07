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
	Kept changed; // sent when the user moves the value; see `on_change`
	SliderLookOf look_of; // the look the styled kit's skin draws in, made on each render; null = `kit::slider_look`
}

<*
 Send the message of `on` (from `cx.on_click` or `cx.handler`) when the user moves its value. Call it in the render that
 places the
 component: `self.slider.on_change(cx, cx.handler(&Main.slider_changed));`. Values set from code send nothing.
*>
fn void entity::Handle{Slider}.on_change(self, Cx* cx, On on) => cx.keep(&self.peek(cx)!!.changed, on);

<*
 How the styled kit's skin draws a slider: styles of its parts. The skin sizes them from the slider: the track is as
 wide as the slider and 4 logical pixels taller than the thumb, the rail as wide as the track, the fill reaches the
 thumb's middle, and the thumb is `thumb` wide and tall. Make one with the styled kit's `slider_look` and change the
 fields that differ.
*>
struct SliderLook {
	Style track; // the element that takes the pointer and the focus, a row that centers the rail and the thumb
	Style rail; // the line along the track, under the thumb
	Style fill; // the rail up to the thumb
	Style thumb; // the knob the user drags; `rounded` 0 = a circle
}

<* Makes a slider's look from the theme, on each render. *>
alias SliderLookOf = fn SliderLook(Theme* theme);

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
