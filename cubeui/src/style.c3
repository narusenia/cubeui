module cubeui;
import flex;

struct Color { char r, g, b, a; }

<* 0xRRGGBB, opaque. *>
fn Color rgb(uint hex) => { (char)(hex >> 16), (char)(hex >> 8), (char)hex, 255 };

struct Shadow
{
	float x, y, blur;
	Color color;
}

// Values that change while the pointer is over the element; a zero color keeps the base value.
struct Hover
{
	Color bg;
	Color border_color;
}

// Tailwind-like style, written as a struct literal: `{ .flex = ROW, .gap = 2, .p = 4, .bg = ... }`.
// Lengths are in logical pixels; 0 means "not set" (sizes then come from content).
struct Style
{
	flex::Direction flex;
	flex::Align align;
	flex::Justify justify;
	float gap;
	float p, px, py;     // padding: all sides, then horizontal / vertical override it
	float w, h;
	float grow;
	Color bg;
	float rounded;       // corner radius
	float border;        // border width
	Color border_color;
	Shadow shadow;
	Hover hover;
	bool drag;           // dragging here moves the window
	Color color;         // text color; zero = DEFAULT_TEXT_COLOR
	float font_size;     // zero = DEFAULT_FONT_SIZE
}

fn flex::Style Style.layout(&self)
{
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
	};
}
