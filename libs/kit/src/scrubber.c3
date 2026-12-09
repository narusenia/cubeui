// A scrubber in the kit's look.
module qbui::kit;
import qbui, qbui::kit::headless;

<* Numbers changed by dragging sideways; see `kit::headless::Scrubber`. *>
alias Scrubber = headless::Scrubber;

<* One value of a scrubber with its label; see `kit::headless::ScrubAxis`. *>
alias ScrubAxis = headless::ScrubAxis;

<* Writes a scrubber's value as it is shown; see `kit::headless::ScrubFormat`. *>
alias ScrubFormat = headless::ScrubFormat;

<* How a scrubber renders in the app's own look; see `kit::headless::ScrubberSkin`. *>
alias ScrubberSkin = headless::ScrubberSkin;

<* How the kit's skin draws a scrubber; see `kit::headless::ScrubberLook`. *>
alias ScrubberLook = headless::ScrubberLook;

<* Makes a scrubber's look from the theme, on each render. *>
alias ScrubberLookOf = headless::ScrubberLookOf;

<*
 A scrubber of one value in the kit's look; see `kit::headless::scrubber`.
 @require step > 0 && decimals >= 0 && min <= max
*>
fn Scrubber scrubber(
	double value = 0,
	double step = 1,
	int decimals = 0,
	String unit = "",
	double min = -double::inf,
	double max = double::inf,
	float width = 0
) {
	Scrubber s = headless::scrubber(value, step, decimals, unit, min, max, width);
	s.skin = &scrubber_skin;
	return s;
}

<*
 A scrubber of the axes `axes` in a row, in the kit's look; see `kit::headless::scrubbers`.
 @require axes.len > 0 && step > 0 && decimals >= 0 && min <= max
*>
fn Scrubber scrubbers(
	ScrubAxis[] axes,
	double step = 1,
	int decimals = 0,
	String unit = "",
	double min = -double::inf,
	double max = double::inf,
	float width = 0
) {
	Scrubber s = headless::scrubbers(axes, step, decimals, unit, min, max, width);
	s.skin = &scrubber_skin;
	return s;
}

<*
 The kit's look of a scrubber: each axis a field as tall as a text field, its label in the axis's color (the muted
 text color when it has none) and its number, centered together, with a border in the focus color while it has the
 focus.
*>
fn ScrubberLook scrubber_look(Theme* t) {
	return {
		.row = { .flex = ROW, .gap = t.space / 2 },
		.field = {
			.flex = ROW,
			.align = CENTER,
			.justify = CENTER,
			.grow = 1,
			.h = t.font_size.md * 2,
			.px = t.space,
			.gap = t.space / 2,
			.bg = t.surface,
			.border = 1,
			.border_color = t.border,
			.rounded = t.radius.md,
			.focused = { .border_color = t.focus },
			.hover = { .bg = t.hover },
		},
		.label = { .color = t.muted, .font_size = t.font_size.sm, .nowrap = true },
		.value = { .color = t.text, .nowrap = true },
	};
}

<* Draws a scrubber in its `look_of`, or in `scrubber_look` of the theme. *>
fn void scrubber_skin(Scrubber* self, Cx* cx) {
	ScrubberLook look = self.look_of ? self.look_of(cx.theme()) : scrubber_look(cx.theme());
	Style row = look.row;
	row.w = self.width;
	row.grow = self.width ? 0 : 1;
	cx.@div(row) {
		foreach (i, axis : self.axes) {
			headless::@scrub_axis(cx, self, (int)i, look.field) {
				if (axis.label.len) {
					Style label = look.label;
					if (axis.color.a) label.color = axis.color;
					cx.text(axis.label, label);
				}
				@pool() {
					DString shown;
					shown.tinit();
					self.write(i, &shown);
					cx.text(shown.str_view(), look.value);
				};
			};
		}
	};
}
