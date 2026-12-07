// A slider in the kit's look.
module qbui::kit;
import qbui, qbui::kit::headless, std::math;

<* A number between two bounds; see `kit::headless::Slider`. *>
alias Slider = headless::Slider;

<* How a slider renders in the app's own look; see `kit::headless::SliderSkin`. *>
alias SliderSkin = headless::SliderSkin;

<* How the kit's skin draws a slider; see `kit::headless::SliderLook`. *>
alias SliderLook = headless::SliderLook;

<* Makes a slider's look from the theme, on each render. *>
alias SliderLookOf = headless::SliderLookOf;

<* A slider at `value`, from `min` to `max`, in the kit's look. *>
fn Slider slider(float value = 0, float min = 0, float max = 1, float step = 0, float width = 200) {
	Slider s = headless::slider(value, min, max, step, width);
	s.skin = &slider_skin;
	return s;
}

<*
 The kit's look of a slider: a thin rail in the border color filled in the primary color up to a round thumb on the
 surface color, and a border in the focus color while it has the focus.
*>
fn SliderLook slider_look(Theme* t) {
	return {
		.track = {
			.align = CENTER,
			.border = 1,
			.border_color = { },
			.rounded = t.radius.sm,
			.focused = { .border_color = t.focus },
			.cursor = POINTER,
		},
		.rail = { .h = 4, .rounded = 2, .bg = t.border },
		.fill = { .h = 4, .rounded = 2, .bg = t.primary },
		.thumb = {
			.bg = t.surface,
			.border = 1,
			.border_color = t.primary,
			.shadow = { .y = 1, .blur = 2, .color = { 0, 0, 0, 64 } },
		},
	};
}

<* Draws a slider in its `look_of`, or in `slider_look` of the theme. *>
fn void slider_skin(Slider* self, Cx* cx) {
	Theme* t = cx.theme();
	SliderLook look = self.look_of ? self.look_of(t) : slider_look(t);
	Style track = look.track;
	track.h = self.thumb + 4;
	headless::@slider_track(cx, self, track ; float at) {
		at -= track.border; // `at` is from the outer edge; the focus border insets the children
		Style rail = look.rail;
		rail.w = self.track_width() - track.border * 2;
		rail.overlay = true; // under the thumb
		cx.@div(rail) {
			Style fill = look.fill;
			fill.w = math::max(0f, at + self.thumb / 2);
			cx.box(fill);
		};
		Style thumb = look.thumb;
		thumb.w = self.thumb;
		thumb.h = self.thumb;
		thumb.x = at;
		thumb.rounded = thumb.rounded ?: self.thumb / 2;
		cx.box(thumb);
	};
}
