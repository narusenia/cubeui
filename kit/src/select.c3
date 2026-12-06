// A select: an entity holding one choice among options, picked from a list that opens under it.
module qbui::kit;
import qbui, qbui::entity, std::math;

<*
 One of `options`, shown in a button that opens the list of them. Click or Enter or Space opens it, Up and Down move
 through it, Enter or a click chooses and Escape or a press outside closes it; while closed, Up and Down change the
 choice at once. Make one with `select`, create it as an entity, place it with `cx.view(handle)` and read `selected`
 in render.
*>
struct Select {
	Allocator allocator;
	String[] options; // copies, owned
	usz selected;
	bool open;
	usz highlighted; // the option Enter chooses while the list is open
	float width;
}

<* A select of copies of `options`, with the one at `selected` chosen. Free it with the entity. *>
fn Select select(Allocator allocator, String[] options, usz selected = 0, float width = 160) {
	String[] copies = alloc::new_array(allocator, String, options.len);
	foreach (i, option : options) copies[i] = option.copy(allocator);
	return { .allocator = allocator, .options = copies, .selected = selected, .width = width };
}

<* Free the copies of the options. *>
fn void Select.free(&self) {
	foreach (option : self.options) option.free(self.allocator);
	alloc::free(self.allocator, self.options.ptr);
}

<* Open the list, or choose the highlighted option when it is open. *>
fn void Select.confirm(&self, Cx* cx) {
	if (self.open) return self.choose(cx, self.highlighted);
	self.open = true;
	self.highlighted = self.selected;
}

<* Choose the option at `index` and close the list. *>
fn void Select.choose(&self, Cx* cx, usz index) {
	if (index < self.options.len) self.selected = index;
	self.open = false;
}

<* Close the list without choosing. *>
fn void Select.close(&self, Cx* cx) => self.open = false;

<* Move the highlight, or the choice while the list is closed, by `by` options, stopping at the ends. *>
fn void Select.step(&self, Cx* cx, int by) {
	if (!self.options.len) return;
	usz* at = self.open ? &self.highlighted : &self.selected;
	*at = (usz)math::clamp((long)*at + by, 0, (long)self.options.len - 1);
}

fn void Select.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	String shown = self.selected < self.options.len ? self.options[self.selected] : "";
	cx.@div(
		{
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
			.focusable = true,
		},
		cx.on_click(&Select.confirm),
		cx.on_key("enter", &Select.confirm),
		cx.on_key("space", &Select.confirm),
		cx.on_key("up", &Select.step, -1),
		cx.on_key("down", &Select.step, 1)
	) {
		cx.text(shown, { .grow = 1, .color = t.text, .ellipsis = true });
		cx.icon(IconName.CHEVRON_DOWN, { .w = 14, .color = t.muted });
		if (self.open) {
			cx.@popup(
				{ .side = BELOW, .gap = 4 },
				{
					.flex = COLUMN,
					.w = self.width,
					.py = t.space,
					.bg = t.popover,
					.border = 1,
					.border_color = t.border,
					.rounded = t.radius.md,
					.shadow = t.shadow,
				},
				cx.on_dismiss(&Select.close)
			) {
				foreach (i, option : self.options) {
					cx.@div(
						{
							.flex = ROW,
							.align = CENTER,
							.gap = t.space,
							.px = t.space * 2,
							.py = t.space,
							.bg = (usz)i == self.highlighted ? t.hover : { },
							.hover = { .bg = t.hover },
						},
						cx.on_click(&Select.choose, (usz)i)
					) {
						cx.text(option, { .grow = 1, .color = t.text, .nowrap = true });
						if ((usz)i == self.selected) cx.icon(IconName.CHECK, { .w = 14, .color = t.primary });
					};
				}
			};
		}
	};
}
