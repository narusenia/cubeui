// A select in the kit's look.
module qbui::kit;
import qbui, qbui::kit::headless, std::math;

<* See `kit::headless::Select`. *>
alias Select = headless::Select;

<*
 A select of copies of `options`, with the one at `selected` chosen, and `icons` before them if given, in the kit's
 look. Free it with the entity.
*>
fn Select select(String[] options, usz selected = 0, float width = 160, Allocator allocator = mem, Icon[] icons = { }) {
	Select x = headless::select(options, selected, width, allocator, icons);
	x.skin = &select_skin;
	return x;
}

<* The kit's look of a select. *>
fn void select_skin(Select* self, Cx* cx) {
	Theme* t = cx.theme();
	String shown = self.selected < self.options.len ? self.options[self.selected] : "";
	Style button = {
		.w = self.width,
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
	};
	headless::@select_button(cx, self, button) {
		Icon shown_icon = self.icon_at(self.selected);
		if (!shown_icon.is_empty()) cx.icon(shown_icon, { .w = t.font_size.md, .color = t.muted });
		cx.text(shown, { .grow = 1, .color = t.text, .ellipsis = true });
		cx.icon(IconName.CHEVRON_DOWN, { .w = 14, .color = t.muted });
		if (self.open) {
			// a scroll region takes no width from its content, so the widest option is measured here
			float widest = 0;
			if (cx.app.fonts.loaded) {
				foreach (option : self.options) {
					@pool() {
						widest = math::max(
							widest,
							cx.app.layout_text(option, float::inf, { .nowrap = true }).lines[0].width
						);
					};
				}
			}
			float row = math::ceil(widest) + t.space * 5 + 14 + 2; // padding, gap, check mark, border
			if (self.icons.len) row += t.font_size.md + t.space;
			Style list = {
				.w = math::max(self.width, row),
				.py = t.space,
				.bg = t.popover,
				.border = 1,
				.border_color = t.border,
				.rounded = t.radius.md,
				.shadow = t.shadow,
			};
			headless::@select_list(cx, self, list, math::round(t.font_size.md * 1.5f) + t.space * 2) {
				foreach (i, option : self.options) {
					Style item = {
						.flex = ROW,
						.align = CENTER,
						.gap = t.space,
						.px = t.space * 2,
						.bg = (usz)i == self.highlighted ? t.hover : { }, // where Enter chooses
						.hover = { .bg = t.hover }
					};
					headless::@option(cx, self, item, (usz)i ; bool highlighted, bool chosen) {
						Icon icon = self.icon_at((usz)i);
						if (!icon.is_empty()) cx.icon(icon, { .w = t.font_size.md, .color = t.muted });
						cx.text(option, { .grow = 1, .color = t.text, .nowrap = true });
						if (chosen) cx.icon(IconName.CHECK, { .w = 14, .color = t.primary });
					};
				}
			};
		}
	};
}
