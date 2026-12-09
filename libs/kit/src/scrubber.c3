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

<* How a skin shows the color of each axis; see `kit::headless::ScrubMark`. *>
alias ScrubMark = headless::ScrubMark;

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
 The kit's look of a scrubber: the axes joined in one box with a border, split by lines in the border color, each as
 tall as a text field with its icon and label at the left in the axis's color (the muted text color when it has none)
 and its number centered in the room left, and a border in the focus color on the axis that has the focus.
*>
fn ScrubberLook scrubber_look(Theme* t) {
	return {
		.row = {
			.flex = ROW,
			.bg = t.surface,
			.border = 1,
			.border_color = t.border,
			.rounded = t.radius.md,
			.clip = true,
		},
		.field = {
			.flex = ROW,
			.align = CENTER,
			.grow = 1,
			.h = t.font_size.md * 2 - 2, // inside the row's border, as tall as a text field
			.border = 1,
			.border_color = { },
			.rounded = t.radius.md - 1,
			.focused = { .border_color = t.focus },
			.hover = { .bg = t.hover },
		},
		.divider = { .w = 1, .bg = t.border },
		.content = { .flex = ROW, .align = CENTER, .gap = t.space, .grow = 1, .px = t.space * 2 },
		.tag = { .flex = ROW, .align = CENTER, .gap = t.space / 2 },
		.number = { .flex = ROW, .justify = CENTER, .grow = 1 },
		.label = { .color = t.muted, .font_size = t.font_size.sm, .nowrap = true },
		.value = { .color = t.text, .nowrap = true },
		.mark = LABEL,
		.bar = 3,
	};
}

<* Draws a scrubber in its `look_of`, or in `scrubber_look` of the theme. *>
fn void scrubber_skin(Scrubber* self, Cx* cx) {
	Theme* t = cx.theme();
	ScrubberLook look = self.look_of ? self.look_of(t) : scrubber_look(t);
	Style row = look.row;
	row.w = self.width;
	row.grow = self.width ? 0 : 1;
	// every axis as wide as the others whatever its number: they start from the same basis and grow by equal shares,
	// where their own widths would make a longer number's axis wider
	Style field = look.field;
	if (field.grow > 0 && !field.basis) {
		field.basis = qbui::ZERO;
		field.min_w = field.min_w ?: t.font_size.md * 3; // not crushed in a parent as narrow as its content
		field.clip = true;
	}
	cx.@div(row) {
		foreach (i, axis : self.axes) {
			if (i) cx.box(look.divider);
			headless::@scrub_axis(cx, self, (int)i, field) {
				if (look.mark == BAR) cx.box(
					{ .w = look.bar, .h = field.h, .bg = axis.color.a ? axis.color : t.border }
				);
				cx.@div(look.content) {
					Style label = look.label;
					if (look.mark == LABEL && axis.color.a) label.color = axis.color;
					if (!axis.icon.is_empty() || axis.label.len) {
						cx.@div(look.tag) {
							if (!axis.icon.is_empty()) cx.icon(
								axis.icon,
								{ .w = t.font_size.sm, .color = label.color }
							);
							if (axis.label.len) cx.text(axis.label, label);
						};
					}
					@pool() {
						DString shown;
						shown.tinit();
						self.write(i, &shown);
						cx.@div(look.number) {
							cx.text(shown.str_view(), look.value);
						};
					};
				};
			};
		}
	};
}
