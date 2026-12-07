// A select in the kit's look.
module qbui::kit;
import qbui, qbui::kit::headless, std::math;

<* See `kit::headless::Select`. *>
alias Select = headless::Select;

<* How a select renders in the app's own look; see `kit::headless::SelectSkin`. *>
alias SelectSkin = headless::SelectSkin;

<* How the kit's skin draws a select; see `kit::headless::SelectLook`. *>
alias SelectLook = headless::SelectLook;

<* Makes a select's look from the theme, on each render. *>
alias SelectLookOf = headless::SelectLookOf;

<*
 A select of copies of `options`, with the one at `selected` chosen, and `icons` before them if given, in the kit's
 look. Free it with the entity.
*>
fn Select select(String[] options, usz selected = 0, float width = 160, Allocator allocator = mem, Icon[] icons = { }) {
	Select x = headless::select(options, selected, width, allocator, icons);
	x.skin = &select_skin;
	return x;
}

<*
 The kit's look of a select: a rounded button on the surface color with a border that takes the focus color and an
 arrow, and a raised list on the popover color with the highlighted option on the hover color and a check mark in the
 primary color after the chosen one.
*>
fn SelectLook select_look(Theme* t) {
	Style option = {
		.flex = ROW,
		.align = CENTER,
		.gap = t.space,
		.px = t.space * 2,
		.hover = { .bg = t.hover },
	};
	Style highlighted_option = option;
	highlighted_option.bg = t.hover;
	return {
		.button = {
			.flex = ROW,
			.align = CENTER,
			.px = t.space * 2,
			.py = t.space * 1.5f,
			.gap = t.space,
			.rounded = t.radius.md,
			.bg = t.surface,
			.border = 1,
			.border_color = t.border,
			.hover = { .bg = t.hover },
			.focused = { .border_color = t.focus },
			.cursor = POINTER,
		},
		.icon = { .w = t.font_size.md, .color = t.muted },
		.text = { .grow = 1, .color = t.text, .ellipsis = true },
		.arrow_icon = { .w = 14, .color = t.muted },
		.arrow = qbui::icon(IconName.CHEVRON_DOWN),
		.list = {
			.py = t.space,
			.bg = t.popover,
			.border = 1,
			.border_color = t.border,
			.rounded = t.radius.md,
			.shadow = t.shadow,
		},
		.row_height = math::round(t.font_size.md * 1.5f) + t.space * 2,
		.option = option,
		.highlighted_option = highlighted_option,
		.option_text = { .grow = 1, .color = t.text, .nowrap = true },
		.check_icon = { .w = 14, .color = t.primary },
		.check = qbui::icon(IconName.CHECK),
	};
}

<* Draws a select in its `look_of`, or in `select_look` of the theme. *>
fn void select_skin(Select* self, Cx* cx) {
	SelectLook look = self.look_of ? self.look_of(cx.theme()) : select_look(cx.theme());
	String shown = self.selected < self.options.len ? self.options[self.selected] : "";
	Style button = look.button;
	button.w = self.width;
	headless::@select_button(cx, self, button) {
		Icon shown_icon = self.icon_at(self.selected);
		if (!shown_icon.is_empty()) cx.icon(shown_icon, look.icon);
		cx.text(shown, look.text);
		cx.icon(look.arrow, look.arrow_icon);
		if (self.open) {
			Style list = look.list;
			list.w = math::max(self.width, widest_option(self, cx, &look));
			headless::@select_list(cx, self, list, look.row_height) {
				foreach (i, option : self.options) {
					Style item = (usz)i == self.highlighted ? look.highlighted_option
						: look.option; // where Enter chooses
					headless::@option(cx, self, item, (usz)i ; bool highlighted, bool chosen) {
						Icon icon = self.icon_at((usz)i);
						if (!icon.is_empty()) cx.icon(icon, look.icon);
						cx.text(option, look.option_text);
						if (chosen) cx.icon(look.check, look.check_icon);
					};
				}
			};
		}
	};
}

// The width of the widest option's row in the list: a scroll region takes no width from its content, so it is measured.
fn float widest_option(Select* self, Cx* cx, SelectLook* look) @private {
	float widest = 0;
	if (cx.app.fonts.loaded) {
		foreach (option : self.options) {
			@pool() {
				widest = math::max(widest, cx.app.layout_text(option, float::inf, { .nowrap = true }).lines[0].width);
			};
		}
	}
	// padding, gap, check mark, border
	float row = math::ceil(widest) + look.option.px * 2 + look.option.gap + look.check_icon.w + look.list.border * 2;
	if (self.icons.len) row += look.icon.w + look.option.gap;
	return row;
}
