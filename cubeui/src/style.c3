module cubeui;
import flex;

<* Main axis of a flex container, re-exported so apps need not import flex. *>
alias Direction = flex::Direction;
<* Where children sit on the cross axis. *>
alias Align = flex::Align;
<* Where children sit on the main axis. *>
alias Justify = flex::Justify;

<* An 8-bit RGBA color, straight alpha. *>
struct Color {
	char r, g, b, a;
}

<* Whether both colors have the same channels. *>
fn bool Color.equals(self, Color other) @operator(==) {
	return self.r == other.r && self.g == other.g && self.b == other.b && self.a == other.a;
}

<* The opaque color written as 0xRRGGBB in `hex`. *>
fn Color rgb(uint hex) => { (char)(hex >> 16), (char)(hex >> 8), (char)hex, 255 };

<* A drop shadow: its offset and blur in logical pixels, and its color. *>
struct Shadow {
	float x, y, blur;
	Color color;
}

<* Values that change while the pointer is over the element; a color with zero alpha keeps the base value. *>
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
}

<*
 Tailwind-like style, written as a struct literal: `{ .flex = ROW, .gap = 2, .p = 4, .bg = ... }`.
 Lengths are in logical pixels; 0 means "not set" (sizes then come from content).
*>
struct Style {
	flex::Direction flex;
	flex::Align align;
	flex::Justify justify;
	float gap;
	float p, px, py; // padding: all sides, then horizontal / vertical override it
	float w, h;
	float grow;
	Color bg;
	float rounded; // corner radius
	float border; // border width
	Color border_color;
	Shadow shadow;
	Hover hover;
	bool drag; // dragging here moves the window
	// text: unset values come from the nearest ancestor that sets them, then the defaults
	Color color; // zero = inherited, else DEFAULT_TEXT_COLOR
	float font_size; // zero = inherited, else DEFAULT_FONT_SIZE
	float line_height; // multiple of the font size; zero = inherited, else the font's own
	Scroll* scroll; // makes the element a scroll region that clips its children
}

<* The layout part of the style for the flex engine, with `px` and `py` applied over `p`. *>
fn flex::Style Style.layout(&self) {
	float x = self.px > 0 ? self.px : self.p;
	float y = self.py > 0 ? self.py : self.p;

	return {
		.direction = self.flex,
		.align = self.align,
		.justify = self.justify,
		.gap = self.gap,
		.padding = { y, x, y, x },
		.width = self.w,
		.height = self.h,
		.grow = self.grow,
		.scroll = self.scroll != null,
	};
}
