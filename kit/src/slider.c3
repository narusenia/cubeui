// A slider: an entity holding a number between two bounds, set by dragging its thumb or with the arrow keys.
module qbui::kit;
import qbui, qbui::entity, std::math, std::time;

<* Size of the thumb, in logical pixels. *>
const float SLIDER_THUMB = 16;

<*
 A number from `min` to `max`, dragged along a track `width` logical pixels wide (0: as wide as its parent lets it
 grow), or moved by `step` with the arrow
 keys (a hundredth of the range when 0) and to its ends with Home and End. Make one with `slider`, create it as an
 entity, place it with `cx.view(handle)` and read `value` in render, which renders the view again when it changes.
*>
struct Slider {
	float value;
	float min, max;
	float step;
	float width;
	bool dragging;
	Measure track; // the slider's size from the last layout
	Kept changed; // sent when the user moves the value; see `kit::on_change`
}

<* A slider at `value`, from `min` to `max`. *>
fn Slider slider(float value = 0, float min = 0, float max = 1, float step = 0, float width = 200) {
	Slider s = { .min = min, .max = max, .step = step, .width = width };
	s.set(value);
	return s;
}

<* Set the value, kept within the bounds and on a step when there is one. *>
fn void Slider.set(&self, float value) {
	value = math::clamp(value, self.min, self.max);
	if (self.step > 0) value = self.min + math::round((value - self.min) / self.step) * self.step;
	self.value = math::clamp(value, self.min, self.max);
}

// The width of the track: the set one, or the one layout gave it.
fn float track_width(Slider* self) @private => self.width ?: math::max(self.track.w, SLIDER_THUMB + 1);

// How far the value is from min to max, 0 to 1.
fn float fraction(Slider* self) @private => self.max > self.min ? (self.value - self.min) / (self.max - self.min) : 0;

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
	float usable = math::max(track_width(self) - SLIDER_THUMB, 1f);
	float t = math::clamp((event.x - SLIDER_THUMB / 2) / usable, 0f, 1f);
	move_to(self, cx, self.min + t * (self.max - self.min)); // the press gave it the focus
}

fn void Slider.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	float width = track_width(self);
	float at = fraction(self) * (width - SLIDER_THUMB);
	cx.@div(
		{
			.w = self.width,
			.grow = self.width ? 0 : 1,
			.measure = &self.track,
			.h = SLIDER_THUMB + 4,
			.align = CENTER,
			.border = 1,
			.border_color = { },
			.rounded = t.radius.sm,
			.focused = { .border_color = t.focus },
			.cursor = POINTER,
			.focusable = true,
		},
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
		// the track, filled up to the thumb, under it
		cx.@div({ .w = width, .h = 4, .rounded = 2, .bg = t.border, .overlay = true }) {
			cx.box({ .w = at + SLIDER_THUMB / 2, .h = 4, .rounded = 2, .bg = t.primary });
		};
		cx.box(
			{
				.w = SLIDER_THUMB,
				.h = SLIDER_THUMB,
				.x = at,
				.rounded = SLIDER_THUMB / 2,
				.bg = t.surface,
				.border = 1,
				.border_color = t.primary,
				.shadow = { .y = 1, .blur = 2, .color = { 0, 0, 0, 64 } },
			}
		);
	};
}
