// Style method chains: `qbui::sx().col().grow(1).p(16).bg(color)`, which completes from the type before each dot.
module qbui;
import flex;

<* A style built by a chain of methods, one per `Style` field; it converts to `Style` wherever one is taken. *>
struct Sx {
	inline Style style;
}

<* Starts a style chain. *>
fn Sx sx() => { };

<* Lays the children out in a row. *>
fn Sx Sx.row(self) => self.flex(ROW);

<* Lays the children out in a column. *>
fn Sx Sx.col(self) => self.flex(COLUMN);

<* Centers the children along both axes. *>
fn Sx Sx.center(self) => self.align(CENTER).justify(CENTER);

<* Sets `flex`. *>
fn Sx Sx.flex(self, flex::Direction value) {
	self.style.flex = value;
	return self;
}

<* Sets `wrap`: a row puts the children that do not fit on further lines, `gap` apart, instead of shrinking them. *>
fn Sx Sx.wrap(self, bool on = true) {
	self.style.wrap = on;
	return self;
}

<* Sets `self_align`: where this element sits across its parent's flex axis. *>
fn Sx Sx.self_align(self, flex::SelfAlign value) {
	self.style.self_align = value;
	return self;
}

<* Sets `align`. *>
fn Sx Sx.align(self, flex::Align value) {
	self.style.align = value;
	return self;
}

<* Sets `justify`. *>
fn Sx Sx.justify(self, flex::Justify value) {
	self.style.justify = value;
	return self;
}

<* Sets `gap`. *>
fn Sx Sx.gap(self, float value) {
	self.style.gap = value;
	return self;
}

<* Sets `p`: padding: all sides, then horizontal / vertical override it. *>
fn Sx Sx.p(self, float value) {
	self.style.p = value;
	return self;
}

<* Sets `px`: padding: all sides, then horizontal / vertical override it. *>
fn Sx Sx.px(self, float value) {
	self.style.px = value;
	return self;
}

<* Sets `py`: padding: all sides, then horizontal / vertical override it. *>
fn Sx Sx.py(self, float value) {
	self.style.py = value;
	return self;
}

<* Sets `pt`: padding of one side (top, right, bottom, left), over `px` / `py` and `p`. *>
fn Sx Sx.pt(self, float value) {
	self.style.pt = value;
	return self;
}

<* Sets `pr`: padding of one side (top, right, bottom, left), over `px` / `py` and `p`. *>
fn Sx Sx.pr(self, float value) {
	self.style.pr = value;
	return self;
}

<* Sets `pb`: padding of one side (top, right, bottom, left), over `px` / `py` and `p`. *>
fn Sx Sx.pb(self, float value) {
	self.style.pb = value;
	return self;
}

<* Sets `pl`: padding of one side (top, right, bottom, left), over `px` / `py` and `p`. *>
fn Sx Sx.pl(self, float value) {
	self.style.pl = value;
	return self;
}

<* Sets `m`: margin, the same way. *>
fn Sx Sx.m(self, float value) {
	self.style.m = value;
	return self;
}

<* Sets `mx`: margin, the same way. *>
fn Sx Sx.mx(self, float value) {
	self.style.mx = value;
	return self;
}

<* Sets `my`: margin, the same way. *>
fn Sx Sx.my(self, float value) {
	self.style.my = value;
	return self;
}

<* Sets `mt`: margin of one side, over `mx` / `my` and `m`. *>
fn Sx Sx.mt(self, float value) {
	self.style.mt = value;
	return self;
}

<* Sets `mr`: margin of one side, over `mx` / `my` and `m`. *>
fn Sx Sx.mr(self, float value) {
	self.style.mr = value;
	return self;
}

<* Sets `mb`: margin of one side, over `mx` / `my` and `m`. *>
fn Sx Sx.mb(self, float value) {
	self.style.mb = value;
	return self;
}

<* Sets `ml`: margin of one side, over `mx` / `my` and `m`. *>
fn Sx Sx.ml(self, float value) {
	self.style.ml = value;
	return self;
}

<* Sets `w`: a set width never shrinks. *>
fn Sx Sx.w(self, float value) {
	self.style.w = value;
	return self;
}

<* Sets `h`: a set width never shrinks. *>
fn Sx Sx.h(self, float value) {
	self.style.h = value;
	return self;
}

<* Sets `min_w`: 0 = no limit. *>
fn Sx Sx.min_w(self, float value) {
	self.style.min_w = value;
	return self;
}

<* Sets `max_w`: 0 = no limit. *>
fn Sx Sx.max_w(self, float value) {
	self.style.max_w = value;
	return self;
}

<* Sets `min_h`: 0 = no limit. *>
fn Sx Sx.min_h(self, float value) {
	self.style.min_h = value;
	return self;
}

<* Sets `max_h`: 0 = no limit. *>
fn Sx Sx.max_h(self, float value) {
	self.style.max_h = value;
	return self;
}

<* Sets `grow`. *>
fn Sx Sx.grow(self, float value) {
	self.style.grow = value;
	return self;
}

<* Sets `basis`: the size along the parent's flex axis to start from before growing. *>
fn Sx Sx.basis(self, float value) {
	self.style.basis = value;
	return self;
}

<* Sets `rotate`: turns the element and its children clockwise around its center, in degrees. *>
fn Sx Sx.rotate(self, float degrees) {
	self.style.rotate = degrees;
	return self;
}

<* Sets `scale`: grows or shrinks the element and its children around its center. *>
fn Sx Sx.scale(self, float value) {
	self.style.scale = value;
	return self;
}

<* Sets `x`: moves the element and its children after layout, without moving anything else. *>
fn Sx Sx.x(self, float value) {
	self.style.x = value;
	return self;
}

<* Sets `y`: moves the element and its children after layout, without moving anything else. *>
fn Sx Sx.y(self, float value) {
	self.style.y = value;
	return self;
}

<* Sets `bg`. *>
fn Sx Sx.bg(self, Color value) {
	self.style.bg = value;
	return self;
}

<* Sets `bg_gradient`: drawn in place of `bg` when it has a kind. *>
fn Sx Sx.bg_gradient(self, Gradient value) {
	self.style.bg_gradient = value;
	return self;
}

<* Sets `fade`: 0 = opaque, 1 = invisible: how far the element and its children fade, on top of the parent's fade. *>
fn Sx Sx.fade(self, float value) {
	self.style.fade = value;
	return self;
}

<* Sets `rounded`: corner radius. *>
fn Sx Sx.rounded(self, float value) {
	self.style.rounded = value;
	return self;
}

<* Sets `border`: border width. *>
fn Sx Sx.border(self, float value) {
	self.style.border = value;
	return self;
}

<* Sets `border_at`: the border inside the box, across its edge, or outside it. *>
fn Sx Sx.border_at(self, BorderAt value) {
	self.style.border_at = value;
	return self;
}

<* Sets `dash`: the border and the outline drawn in dashes this long, with gaps as long. *>
fn Sx Sx.dash(self, float value) {
	self.style.dash = value;
	return self;
}

<* Sets `outline`: the width of a line around the element, outside its box. *>
fn Sx Sx.outline(self, float value) {
	self.style.outline = value;
	return self;
}

<* Sets `outline_offset`: the gap between the box and its outline. *>
fn Sx Sx.outline_offset(self, float value) {
	self.style.outline_offset = value;
	return self;
}

<* Sets `outline_color`. *>
fn Sx Sx.outline_color(self, Color value) {
	self.style.outline_color = value;
	return self;
}

<* Sets `border_top`: the top border's width, over `border`. *>
fn Sx Sx.border_top(self, float value) {
	self.style.border_top = value;
	return self;
}

<* Sets `border_right`: the right border's width, over `border`. *>
fn Sx Sx.border_right(self, float value) {
	self.style.border_right = value;
	return self;
}

<* Sets `border_bottom`: the bottom border's width, over `border`. *>
fn Sx Sx.border_bottom(self, float value) {
	self.style.border_bottom = value;
	return self;
}

<* Sets `border_left`: the left border's width, over `border`. *>
fn Sx Sx.border_left(self, float value) {
	self.style.border_left = value;
	return self;
}

<* Sets `border_color`. *>
fn Sx Sx.border_color(self, Color value) {
	self.style.border_color = value;
	return self;
}

<* Sets `shadow`. *>
fn Sx Sx.shadow(self, Shadow value) {
	self.style.shadow = value;
	return self;
}

<* Sets `hover`. *>
fn Sx Sx.hover(self, Hover value) {
	self.style.hover = value;
	return self;
}

<* Sets `pressed`: while the left button is held down on it or a child, over the hover colors. *>
fn Sx Sx.pressed(self, Hover value) {
	self.style.pressed = value;
	return self;
}

<* Sets `drop_over`: while a dragged value it accepts (`on_drop`) is over it. *>
fn Sx Sx.drop_over(self, Hover value) {
	self.style.drop_over = value;
	return self;
}

<* Sets `focused`: while it has the keyboard focus, over the hover and pressed colors: a focus ring with `border`. *>
fn Sx Sx.focused(self, Hover value) {
	self.style.focused = value;
	return self;
}

<* Sets `drag`: dragging here moves the window. *>
fn Sx Sx.drag(self, bool on = true) {
	self.style.drag = on;
	return self;
}

<* Sets `cursor`: the pointer's shape over the element; DEFAULT = the parent's. *>
fn Sx Sx.cursor(self, Cursor value) {
	self.style.cursor = value;
	return self;
}

<* Sets `focusable`: pressing the element, or Tab, gives the focus to the entity that rendered it. *>
fn Sx Sx.focusable(self, bool on = true) {
	self.style.focusable = on;
	return self;
}

<* Sets `takes_tab`: while focused, Tab goes to its key handlers; Ctrl+Tab moves the focus instead. *>
fn Sx Sx.takes_tab(self, bool on = true) {
	self.style.takes_tab = on;
	return self;
}

<* Sets `text_caret`: while its entity has the focus: text input is on, and input method candidates appear here. *>
fn Sx Sx.text_caret(self, bool on = true) {
	self.style.text_caret = on;
	return self;
}

<* Sets `color`: zero = inherited, else DEFAULT_TEXT_COLOR. *>
fn Sx Sx.color(self, Color value) {
	self.style.color = value;
	return self;
}

<* Sets `font_size`: zero = inherited, else DEFAULT_FONT_SIZE. *>
fn Sx Sx.font_size(self, float value) {
	self.style.font_size = value;
	return self;
}

<* Sets `font`: zero = inherited, else the font `load_font` sets. *>
fn Sx Sx.font(self, FontId value) {
	self.style.font = value;
	return self;
}

<* Sets `line_height`: multiple of the font size; zero = inherited, else the font's own. *>
fn Sx Sx.line_height(self, float value) {
	self.style.line_height = value;
	return self;
}

<* Sets `nowrap`: text: one line that never wraps, its spaces counted in its width. *>
fn Sx Sx.nowrap(self, bool on = true) {
	self.style.nowrap = on;
	return self;
}

<* Sets `z`: drawn over siblings of a lower `z`, and pressed before them. *>
fn Sx Sx.z(self, short value) {
	self.style.z = value;
	return self;
}

<* Sets `overlay`: takes no room along the parent's flex axis: the next sibling starts where it does, under it. *>
fn Sx Sx.overlay(self, bool on = true) {
	self.style.overlay = on;
	return self;
}

<* Sets `ellipsis`: text: one line, no wider than its parent allows, cut with "…" where it does not fit. *>
fn Sx Sx.ellipsis(self, bool on = true) {
	self.style.ellipsis = on;
	return self;
}

<* Sets `max_lines`: wrapped text: at most this many lines, the last cut with "…" when there is more; 0 = all. *>
fn Sx Sx.max_lines(self, ushort value) {
	self.style.max_lines = value;
	return self;
}

<* Sets `clip`: cuts the children to the element's rounded rect, as a scroll region does, without scrolling. *>
fn Sx Sx.clip(self, bool on = true) {
	self.style.clip = on;
	return self;
}

<* Sets `scroll`: makes the element a scroll region that clips its children. *>
fn Sx Sx.scroll(self, Scroll* value) {
	self.style.scroll = value;
	return self;
}

<* Sets `measure`: where layout writes the element's size. *>
fn Sx Sx.measure(self, Measure* value) {
	self.style.measure = value;
	return self;
}

<* Sets `scroll_bar`. *>
fn Sx Sx.scroll_bar(self, ScrollBar value) {
	self.style.scroll_bar = value;
	return self;
}

<* Sets `transition`: colors, fade, position and size move to new values over it instead of jumping. *>
fn Sx Sx.transition(self, Transition value) {
	self.style.transition = value;
	return self;
}

<*
 Sets `key`: names the element across renders wherever it is among its siblings (a row of a list); 0 = by its place.
*>
fn Sx Sx.key(self, ulong value) {
	self.style.key = value;
	return self;
}
