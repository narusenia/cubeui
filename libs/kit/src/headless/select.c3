// A select: an entity holding one choice among options, picked from a list that opens under it; its look is its skin's.
module qbui::kit::headless;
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
	Icon[] icons; // an icon before each option, copied and owned; empty = none
	usz selected;
	bool open;
	usz highlighted; // the option Enter chooses while the list is open
	float width;
	float max_height; // of the open list, in logical pixels; taller lists scroll
	Scroll list;
	float row_height; // of an option, as the last render laid it out
	bool revealing; // the next render scrolls the list to the highlighted option
	SelectSkin skin; // renders it; null = nothing
	Kept changed; // sent when the user chooses another option; see `on_change`
	SelectLookOf look_of; // the look the styled kit's skin draws in, made on each render; null = `kit::select_look`
}

<*
 Send the message of `on` (from `cx.on_click` or `cx.handler`) when the user chooses another option. Call it in the
 render that places the
 component: `self.select.on_change(cx, cx.handler(&Main.select_changed));`. Values set from code send nothing.
*>
fn void entity::Handle{Select}.on_change(self, Cx* cx, On on) => cx.keep(&self.peek(cx)!!.changed, on);

<*
 How the styled kit's skin draws a select: styles of its button and its list, and its icons. The skin makes the button
 `width` wide and the list as wide as the button or its widest option, whichever is wider. Make one with
 the styled kit's `select_look` and change the fields that differ.
*>
struct SelectLook {
	Style button; // the button, a row of the chosen option's icon and text and the arrow
	Style icon; // an option's icon, in the button and in the list
	Style text; // the chosen option's text in the button
	Style arrow_icon; // the arrow at the end of the button
	Icon arrow;
	Style list; // the open list, a column of the options that scrolls past `max_height`
	float row_height; // of an option in the list
	Style option; // an option, a row of its icon, its text and the check mark
	Style highlighted_option; // the option Enter chooses
	Style option_text; // an option's text in the list
	Style check_icon; // the check mark after the chosen option
	Icon check;
}

<* Makes a select's look from the theme, on each render. *>
alias SelectLookOf = fn SelectLook(Theme* theme);

<*
 How a select renders in the app's own look: `kit::headless::@select_button` for the button, and while `open`,
 `@select_list` holding an `@option` for each option.
*>
alias SelectSkin = fn void(Select* self, Cx* cx);

<*
 A select of copies of `options`, with the one at `selected` chosen, and `icons`, one before each option, if given.
 Free it with the entity.
*>
fn Select select(String[] options, usz selected = 0, float width = 160, Allocator allocator = mem, Icon[] icons = { }) {
	return {
		.allocator = allocator,
		.options = copies_of(allocator, options),
		.icons = icon_copies(allocator, icons),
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

// A copy of `icons`, or none.
fn Icon[] icon_copies(Allocator allocator, Icon[] icons) @private {
	if (!icons.len) return { };
	Icon[] copies = alloc::new_array(allocator, Icon, icons.len);
	copies[..] = icons[..];
	return copies;
}

<* The icon before the option at `index`; the zero Icon when it has none. *>
fn Icon Select.icon_at(&self, usz index) => index < self.icons.len ? self.icons[index] : { };

<* Free the copies of the options. *>
fn void Select.free(&self) {
	foreach (option : self.options) option.free(self.allocator);
	alloc::free(self.allocator, self.options.ptr);
	if (self.icons.len) alloc::free(self.allocator, self.icons.ptr);
	self.changed.free();
}

<*
 Show copies of `options` and `icons` in place of the ones it has, with the one at `selected` chosen; sends no change.
*>
fn void Select.set_options(&self, String[] options, usz selected = 0, Icon[] icons = { }) {
	foreach (option : self.options) option.free(self.allocator);
	alloc::free(self.allocator, self.options.ptr);
	if (self.icons.len) alloc::free(self.allocator, self.icons.ptr);
	self.options = copies_of(self.allocator, options);
	self.icons = icon_copies(self.allocator, icons);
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
	if (self.skin) return self.skin(self, cx);
	cx.box();
}

<*
 The button of a select's skin, with `style`: it takes the focus, and a click, Enter or Space opens the list (or
 chooses the highlighted option while it is open); Up and Down move through the list, or change the choice while it
 is closed. Put `@select_list` inside it while the select is `open`.
*>
macro void @select_button(Cx* cx, Select* select, Style style; @body()) {
	style.focusable = true;
	cx.@div(
		style,
		cx.on_click(&Select.confirm),
		cx.on_key("enter", &Select.confirm),
		cx.on_key("space", &Select.confirm),
		cx.on_key("up", &Select.step, -1),
		cx.on_key("down", &Select.step, 1)
	) {
		@body();
	};
}

<*
 The open list of a select, in a popup under its button with `style`: a column of `@option`s, each `row_height` logical
 pixels tall, that scrolls past the select's `max_height` and keeps the highlighted option in view. A press outside or
 Escape closes it. `style.w` sets its width; its vertical padding is counted in its height.
*>
macro void @select_list(Cx* cx, Select* select, Style style, float row_height; @body()) {
	select.row_height = row_height; // rows of one height, so the list knows how tall it is before layout
	float pad = style.layout().padding.top;
	float content = select.options.len * row_height + pad + style.layout().padding.bottom;
	if (select.revealing) {
		// a list that just opened has no view yet
		if (!select.list.view_h) select.list.view_h = math::min(content, select.max_height);
		select.list.reveal(0, pad + select.highlighted * row_height, 1, row_height);
		select.revealing = false;
	}
	style.flex = COLUMN;
	style.h = math::min(content, select.max_height);
	style.scroll = &select.list;
	cx.@popup({ .side = BELOW, .gap = 4 }, style, cx.on_dismiss(&Select.close)) {
		@body();
	};
}

<*
 The option at `index` of a select's open list, with `style`, as tall as the list's rows; the body gets whether it is
 highlighted (where Enter chooses; `select.highlighted`) and whether it is the chosen one. A click chooses it.
*>
macro void @option(Cx* cx, Select* select, Style style, usz index; @body(bool highlighted, bool chosen)) {
	style.h = select.row_height;
	cx.@div(style, cx.on_click(&Select.choose, index)) {
		@body(index == select.highlighted, index == select.selected);
	};
}
