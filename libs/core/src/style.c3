module qbui;
import flex, std::math, std::time;

<* Main axis of a flex container, re-exported so apps need not import flex. *>
alias Direction = flex::Direction;
<* Where children sit on the cross axis. *>
alias Align = flex::Align;
<* Where one element sits on its parent's cross axis; PARENT takes the parent's `align`. *>
alias SelfAlign = flex::SelfAlign;

<* Where the border lies against the element's box. *>
enum BorderAt : char {
	INSIDE, // within the box, taking room from the content
	CENTER, // across the box's edge, taking room for its inner half
	OUTSIDE, // around the box, taking no room, so its width never moves the content
}

<* How an element and its children take part in pointer hit testing. *>
enum PointerEvents : char {
	AUTO, // the element and its children receive pointer events (default)
	NONE, // neither this element nor its children receive pointer events; clicks pass through to whatever lies underneath
	BOX_NONE, // this element's own empty area lets clicks pass through, while its children still receive pointer events
}
<* Where children sit on the main axis. *>
alias Justify = flex::Justify;
<* A `w`, `h` or `basis` of exactly 0, where a plain 0 means "not set": `.w = qbui::ZERO`. *>
const float ZERO = flex::ZERO;

<* An 8-bit RGBA color, straight alpha. *>
struct Color {
	char r, g, b, a;
}

<* Whether both colors have the same channels. *>
fn bool Color.equals(self, Color other) @operator(==) {
	return self.r == other.r && self.g == other.g && self.b == other.b && self.a == other.a;
}

<* The same color with alpha `a` (0 transparent, 255 opaque): `t.primary.alpha(48)`. *>
fn Color Color.alpha(self, char a) => { self.r, self.g, self.b, a };

<* The opaque color written as 0xRRGGBB in `hex`. *>
fn Color rgb(uint hex) => { (char)(hex >> 16), (char)(hex >> 8), (char)hex, 255 };

<* A drop shadow: its offset and blur in logical pixels, and its color. *>
struct Shadow {
	float x, y, blur;
	Color color;
}

<* How a gradient spreads its colors over an element. *>
enum GradientKind {
	NONE,
	LINEAR, // along a line through the center at `angle`
	RADIAL, // outward from the center, reaching the stop at 1 at the nearest sides: an ellipse in a rectangle
}

<* A color at a place along a gradient: 0 at its start, 1 at its end. *>
struct GradientStop {
	Color color;
	float at;
}

<* The most stops a gradient holds. *>
const int GRADIENT_STOPS = 8;

<*
 A background that moves between colors, drawn in the element's rounded rect under its border like `bg`. Make one
 with `linear_gradient` or `radial_gradient`.
*>
struct Gradient {
	GradientKind kind;
	float angle; // degrees, as in CSS: 0 goes to the top, 90 to the right
	GradientStop[GRADIENT_STOPS] stops; // sorted by `at`
	int count;
}

<*
 A gradient along `angle` degrees (0: bottom to top, 90: left to right, as in CSS) through `stops`, at most
 GRADIENT_STOPS; the rest are left out.
 @require stops.len >= 2 : "a gradient needs two stops"
*>
fn Gradient linear_gradient(float angle, GradientStop[] stops) => make_gradient(LINEAR, angle, stops);

<*
 A gradient from the center outward through `stops`, at most GRADIENT_STOPS.
 @require stops.len >= 2 : "a gradient needs two stops"
*>
fn Gradient radial_gradient(GradientStop[] stops) => make_gradient(RADIAL, 0, stops);

fn Gradient make_gradient(GradientKind kind, float angle, GradientStop[] stops) @private {
	Gradient g = { .kind = kind, .angle = angle, .count = (int)math::min(stops.len, (sz)GRADIENT_STOPS) };
	for (int i = 0; i < g.count; i++) g.stops[i] = stops[i];
	return g;
}

<* Colors for while the pointer is over the element, or presses it; a color with zero alpha keeps the base value. *>
struct Hover {
	Color bg;
	Color border_color;
}

<*
 Scroll position of a scroll region. The entity that renders the region keeps it and passes it as
 `.scroll = &self.scroll`; it must stay valid while the element tree is in use.
*>
struct Scroll {
	float x, y; // how far the content is scrolled, in logical pixels
	float max_x, max_y; // set by layout, after render: render sees the values of the last frame
	float view_w, view_h; // the region's size, set by layout like max_x and max_y
	bool resized; // layout changed view_w or view_h, or moved x or y back inside the content; the App renders the region's entity again, which clears it
	char hover; // the thumb under the pointer, drawn darker: 1 = vertical, 2 = horizontal, 0 = none; set by the App
	// the rest is set by the App for thumbs that hide (`ScrollBar.mode = AUTO_HIDE`)
	float shown; // how much they show, from 0 (hidden) to 1
	Duration hide_at; // when they have faded out; 0 = they never showed
	float seen_x, seen_y; // the position at the last frame, to notice scrolling
}

<*
 Scrolls by the least needed to show the box at `x`, `y`, `w` by `h`, such as a caret: logical pixels in the content,
 from the region's top-left corner when not scrolled. A box larger than the region shows its top or left edge. Layout
 keeps the position within the content, so a box past its end shows as much as there is.
*>
fn void Scroll.reveal(&self, float x, float y, float w, float h) {
	self.x = reveal_axis(self.x, self.view_w, x, w);
	self.y = reveal_axis(self.y, self.view_h, y, h);
}

fn float reveal_axis(float at, float view, float start, float length) @private {
	if (start + length > at + view) at = start + length - view;
	if (start < at) at = start;
	return at;
}

<*
 Where layout writes an element's size and place, for a component that sizes its parts by the room it got, such as a
 split pane, or draws between its parts, such as the wires of a node editor; the entity that renders the element
 renders again when the size changes, not the place. Kept by that entity, like a Scroll.
*>
struct Measure {
	float w, h; // logical pixels, from the last layout
	bool changed; // set by layout, cleared when the entity is asked to render again
	float x, y; // the top-left corner in the window, in logical pixels, after moves and scrolling
}

<* When a scroll region shows its thumbs. *>
enum ScrollBarMode {
	ALWAYS, // while the content does not fit
	AUTO_HIDE, // while it scrolls or the pointer is over the region, fading out SCROLL_BAR_REST after
	HIDDEN, // never: no thumbs, and no track to press; the wheel and keys still scroll
}

<* Look of a scroll region's thumbs; zero values take SCROLL_BAR_WIDTH and SCROLL_BAR_COLOR. *>
struct ScrollBar {
	float width; // logical pixels
	Color color;
	ScrollBarMode mode;
}

<*
 Tailwind-like style, written as a struct literal: `{ .flex = ROW, .gap = 2, .p = 4, .bg = ... }`.
 Lengths are in logical pixels; 0 means "not set" (sizes then come from content).
*>
struct Style {
	flex::Direction flex;
	bool wrap; // a row puts the children that do not fit on further lines, `gap` apart, instead of shrinking them
	flex::Align align;
	flex::SelfAlign self_align; // where this element sits across its parent's flex axis; PARENT = the parent's `align`
	flex::Justify justify;
	float gap;
	float p, px, py; // padding: all sides, then horizontal / vertical override it
	float pt, pr, pb, pl; // padding of one side (top, right, bottom, left), over `px` / `py` and `p`
	float m, mx, my; // margin, the same way
	float mt, mr, mb, ml; // margin of one side, over `mx` / `my` and `m`
	float w, h; // 0 = from content, `ZERO` = 0; a set width never shrinks
	float min_w, max_w, min_h, max_h; // 0 = no limit
	float grow;
	float basis; // the size along the parent's flex axis to start from before growing, over `w` / `h` and the content
	float x, y; // moves the element and its children after layout, without moving anything else
	float rotate; // turns the element and its children clockwise around its center, in degrees, after layout
	float scale; // grows or shrinks the element and its children around its center after layout; 0 = 1
	Color bg;
	Gradient bg_gradient; // drawn in place of `bg` when it has a kind
	float fade; // 0 = opaque, 1 = invisible: how far the element and its children fade, on top of the parent's fade
	float rounded; // corner radius
	float border; // border width
	float border_top, border_right, border_bottom, border_left; // the width of one side, over `border`
	BorderAt border_at; // where the border lies: inside the box (the default), across its edge, or outside it
	float dash; // the border, and the outline, drawn in dashes this long with gaps as long; 0 = solid
	float outline; // a line this wide around the element, outside its box, which takes no room
	float outline_offset; // the gap between the box and its outline
	Color outline_color;
	Color border_color;
	Shadow shadow;
	Hover hover;
	Hover pressed; // while the left button is held down on it or a child, over the hover colors
	Hover drop_over; // while a dragged value it accepts (`on_drop`) is over it
	Hover focused; // while it has the keyboard focus, over the hover and pressed colors: a focus ring with `border`
	bool drag; // dragging here moves the window
	Cursor cursor; // the pointer's shape over the element; DEFAULT = the parent's
	bool focusable; // pressing the element, or Tab, gives the focus to the entity that rendered it
	bool takes_tab; // while focused, Tab goes to its key handlers; Ctrl+Tab moves the focus instead
	bool text_caret; // while its entity has the focus: text input is on, and input method candidates appear here
	// text: unset values come from the nearest ancestor that sets them, then the defaults
	Color color; // zero = inherited, else DEFAULT_TEXT_COLOR
	float font_size; // zero = inherited, else DEFAULT_FONT_SIZE
	FontId font; // zero = inherited, else the font `load_font` sets
	float line_height; // multiple of the font size; zero = inherited, else the font's own
	bool nowrap; // text: one line that never wraps, its spaces counted in its width
	bool overlay; // takes no room along the parent's flex axis: the next sibling starts where it does, under it
	short z; // drawn over siblings of a lower `z`, and pressed before them; those of one `z` in tree order
	PointerEvents pointer_events; // AUTO = normal hit testing; NONE = click-through (subtree); BOX_NONE = container click-through, children interactive
	bool ellipsis; // text: one line, no wider than its parent allows, cut with "…" where it does not fit
	ushort max_lines; // wrapped text: at most this many lines, the last cut with "…" when there is more; 0 = all
	bool clip; // cuts the children to the element's rounded rect, as a scroll region does, without scrolling
	Scroll* scroll; // makes the element a scroll region that clips its children
	Measure* measure; // where layout writes the element's size
	ScrollBar scroll_bar;
	Transition transition; // colors, fade, position and size move to new values over it instead of jumping
	ulong key; // names the element across renders wherever it is among its siblings (a row of a list); 0 = by its place
}

<* The border's width on the top, right, bottom and left: each side's own, else `border`. *>
fn float[4] Style.border_sides(&self) {
	return {
		self.border_top ?: self.border,
		self.border_right ?: self.border,
		self.border_bottom ?: self.border,
		self.border_left ?: self.border
	};
}

<* The room the border takes inside the box on each side: all of it, half or none, by `border_at`. *>
fn float[4] Style.border_room(&self) {
	float[4] b = self.border_sides();
	switch (self.border_at) {
		case INSIDE: return b;
		case CENTER: return { b[0] / 2, b[1] / 2, b[2] / 2, b[3] / 2 };
		case OUTSIDE: return { };
	}
}

<*
 The layout part of the style for the flex engine, with one side (`pt`) over `px` / `py` over `p`, and the same for
 the margin.
*>
fn flex::Style Style.layout(&self) {
	float x = self.px > 0 ? self.px : self.p;
	float y = self.py > 0 ? self.py : self.p;
	float mx = self.mx ?: self.m; // margins may be negative
	float my = self.my ?: self.m;
	// the part of the border inside the box: the children start inside it
	float[4] b = self.border_room();
	flex::Edges padding = {
		(self.pt ?: y) + b[0],
		(self.pr ?: x) + b[1],
		(self.pb ?: y) + b[2],
		(self.pl ?: x) + b[3]
	};
	flex::Edges margin = { self.mt ?: my, self.mr ?: mx, self.mb ?: my, self.ml ?: mx };

	return {
		.direction = self.flex,
		.align = self.align,
		.self_align = self.self_align,
		.justify = self.justify,
		.gap = self.gap,
		.padding = padding,
		.margin = margin,
		.width = self.w,
		.height = self.h,
		.min_width = self.min_w,
		.max_width = self.max_w,
		.min_height = self.min_h,
		.max_height = self.max_h,
		.grow = self.grow,
		.basis = self.basis,
		.scroll = self.scroll != null,
		.overlay = self.overlay,
		.wrap = self.wrap,
	};
}
