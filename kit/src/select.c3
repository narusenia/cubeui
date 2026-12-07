// A select: an entity holding one choice among options, picked from a list that opens under it.
module qbui::kit;
import qbui, qbui::entity, std::math;

<*
 One of `options`, shown in a button that opens the list of them. Click or Enter or Space opens it, Up and Down move
 through it, Enter or a click chooses and Escape or a press outside closes it; while closed, Up and Down change the
 choice at once. Make one with `select`, create it as an entity, place it with `cx.view(handle)` and read `selected`
 in render. A list taller than `max_height` scrolls, and keeps the highlighted option in view.
*>
struct Select {
	Allocator allocator;
	String[] options; // copies, owned
	usz selected;
	bool open;
	usz highlighted; // the option Enter chooses while the list is open
	float width;
	float max_height; // of the open list, in logical pixels; taller lists scroll
	Scroll list;
	float row_height; // of an option, as the last render laid it out
	bool revealing; // the next render scrolls the list to the highlighted option
	Kept changed; // sent when the user chooses another option; see `kit::on_change`
}

<* A select of copies of `options`, with the one at `selected` chosen. Free it with the entity. *>
fn Select select(String[] options, usz selected = 0, float width = 160, Allocator allocator = mem) {
	return {
		.allocator = allocator,
		.options = copies_of(allocator, options),
		.selected = selected,
		.width = width,
		.max_height = 240
	};
}

// Copies of `strings` and of the slice holding them.
fn String[] copies_of(Allocator allocator, String[] strings) @private {
	String[] copies = alloc::new_array(allocator, String, strings.len);
	foreach (i, s : strings) copies[i] = s.copy(allocator);
	return copies;
}

<* Free the copies of the options. *>
fn void Select.free(&self) {
	foreach (option : self.options) option.free(self.allocator);
	alloc::free(self.allocator, self.options.ptr);
	self.changed.free();
}

<* Show copies of `options` in place of the ones it has, with the one at `selected` chosen; sends no change. *>
fn void Select.set_options(&self, String[] options, usz selected = 0) {
	foreach (option : self.options) option.free(self.allocator);
	alloc::free(self.allocator, self.options.ptr);
	self.options = copies_of(self.allocator, options);
	self.selected = options.len ? math::min(selected, (usz)options.len - 1) : 0;
	self.highlighted = self.selected;
	self.open = false;
}

<* Open the list, or choose the highlighted option when it is open. *>
fn void Select.confirm(&self, Cx* cx) {
	if (self.open) return self.choose(cx, self.highlighted);
	self.open = true;
	self.highlighted = self.selected;
	self.list = { };
	self.revealing = true;
}

<* Choose the option at `index` and close the list. *>
fn void Select.choose(&self, Cx* cx, usz index) {
	usz before = self.selected;
	if (index < self.options.len) self.selected = index;
	self.open = false;
	if (self.selected != before) cx.send(self.changed);
}

<* Close the list without choosing. *>
fn void Select.close(&self, Cx* cx) => self.open = false;

<* Move the highlight, or the choice while the list is closed, by `by` options, stopping at the ends. *>
fn void Select.step(&self, Cx* cx, int by) {
	if (!self.options.len) return;
	usz* at = self.open ? &self.highlighted : &self.selected;
	usz before = *at;
	*at = (usz)math::clamp((long)*at + by, 0, (long)self.options.len - 1);
	if (self.open) self.revealing = true;
	if (!self.open && *at != before) cx.send(self.changed);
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
			// rows of one height, so the list knows how tall it is before layout
			self.row_height = math::round(t.font_size.md * 1.5f) + t.space * 2;
			float content = self.options.len * self.row_height + t.space * 2;
			if (self.revealing) {
				// options start below the list's top padding; a list that just opened has no view yet
				if (!self.list.view_h) self.list.view_h = math::min(content, self.max_height);
				self.list.reveal(0, t.space + self.highlighted * self.row_height, 1, self.row_height);
				self.revealing = false;
			}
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
			cx.@popup(
				{ .side = BELOW, .gap = 4 },
				{
					.flex = COLUMN,
					.w = math::max(self.width, row),
					.h = math::min(content, self.max_height),
					.scroll = &self.list,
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
							.h = self.row_height,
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
