// A slider in the kit's look.
module qbui::kit;
import qbui, qbui::kit::headless, std::math;

<* A number between two bounds; see `kit::headless::Slider`. *>
alias Slider = headless::Slider;

<* A slider at `value`, from `min` to `max`, in the kit's look. *>
fn Slider slider(float value = 0, float min = 0, float max = 1, float step = 0, float width = 200) {
	Slider s = headless::slider(value, min, max, step, width);
	s.skin = &slider_skin;
	return s;
}

<* The kit's look of a slider: a thin track filled up to a round thumb. *>
fn void slider_skin(Slider* self, Cx* cx) {
	Theme* t = cx.theme();
	Style track = {
		.h = self.thumb + 4,
		.align = CENTER,
		.border = 1,
		.border_color = { },
		.rounded = t.radius.sm,
		.focused = { .border_color = t.focus },
		.cursor = POINTER,
	};
	headless::@slider_track(cx, self, track ; float at) {
		at -= track.border; // `at` is from the outer edge; the focus border insets the children
		// the track, filled up to the thumb, under it
		cx.@div({ .w = self.track_width() - track.border * 2, .h = 4, .rounded = 2, .bg = t.border, .overlay = true }) {
			cx.box({ .w = math::max(0f, at + self.thumb / 2), .h = 4, .rounded = 2, .bg = t.primary });
		};
		cx.box(
			{
				.w = self.thumb,
				.h = self.thumb,
				.x = at,
				.rounded = self.thumb / 2,
				.bg = t.surface,
				.border = 1,
				.border_color = t.primary,
				.shadow = { .y = 1, .blur = 2, .color = { 0, 0, 0, 64 } },
			}
		);
	};
}
