// Queries on wrapped text: the byte at a point, where a byte is, line boxes and caret rectangles.
module text;
import std::math;

<* A rectangle in pixels from the top-left corner of the text. *>
struct TextBox {
	float x, y, w, h;
}

<*
 Text wrapped as `Font.wrap` wraps it, with its lines `line_spacing` apart, for mapping points to bytes and back.
 Make one with `Font.layout`, free it with `free`. Positions are in pixels from the text's top-left corner.
*>
struct Layout {
	Allocator allocator;
	String text; // not owned: keep it while the layout is used
	Line[] lines;
	float[] prefix; // prefix[i] is the width of bytes [0, i) set on one line
	float line_spacing;
}

<*
 The layout of `s` at `size` pixels, wrapped into `max_width` (`float::inf` for none), with baselines `line_spacing`
 pixels apart. Memory comes from `allocator`; free it with `free`.
*>
fn Layout Font.layout(&self, String s, float size, float max_width, float line_spacing, Allocator allocator) {
	Layout layout = { .allocator = allocator, .text = s, .line_spacing = line_spacing };
	layout.lines = self.wrap(s, size, max_width, allocator);
	@pool() {
		layout.prefix = alloc::clone_slice(allocator, self.prefix_widths(s, size));
	};
	return layout;
}

<* Frees the lines and widths. *>
fn void Layout.free(&self) {
	alloc::free(self.allocator, self.lines.ptr);
	alloc::free(self.allocator, self.prefix.ptr);
	*self = { };
}

<*
 The line, counted from 0, that holds byte `at`. A byte where a wrapped line starts is on that line, so a caret there
 shows at the start of the next line.
 @require at >= 0 && at <= self.text.len
*>
fn sz Layout.line_of(&self, sz at) {
	sz low = 0;
	sz high = self.lines.len - 1;
	while (low < high) {
		sz mid = (low + high + 1) / 2;
		if (self.lines[mid].start <= at) {
			low = mid;
		} else {
			high = mid - 1;
		}
	}
	return low;
}

<*
 Where byte `at` starts: the x on its line and the top of the line.
 @require at >= 0 && at <= self.text.len
*>
fn float[<2>] Layout.position_of(&self, sz at) {
	sz line = self.line_of(at);
	return { self.prefix[at] - self.prefix[self.lines[line].start], line * self.line_spacing };
}

<*
 The box of line `line`: as wide as its text without trailing spaces, as high as the line spacing.
 @require line >= 0 && line < self.lines.len
*>
fn TextBox Layout.line_box(&self, sz line) {
	return { 0, line * self.line_spacing, self.lines[line].width, self.line_spacing };
}

<*
 The caret before byte `at`: `width` pixels wide, as high as its line.
 @require at >= 0 && at <= self.text.len
*>
fn TextBox Layout.caret_rect(&self, sz at, float width = 1) {
	float[<2>] p = self.position_of(at);
	return { p.x, p.y, width, self.line_spacing };
}

<*
 The character boundary nearest to the point `x`, `y`: on the line under `y`, or the first or last line when `y` is
 above or below the text.
*>
fn sz Layout.offset_at(&self, float x, float y) {
	sz line = (sz)math::clamp(math::floor(y / self.line_spacing), 0f, (float)(self.lines.len - 1));
	Line l = self.lines[line];
	// lines but the last end before their '\n' or trailing spaces, so the caret stays on the line under the point
	sz end = line + 1 < self.lines.len ? l.end : self.text.len;
	float left = self.prefix[l.start];

	sz best = l.start;
	for (sz at = l.start; at <= end; at++) {
		if (at < self.text.len && at > l.start && (self.text[at] & 0xC0) == 0x80) continue; // inside a character
		// later wins a tie: inside a cluster of several characters the widths stay at its end, where the caret goes
		if (math::abs(self.prefix[at] - left - x) <= math::abs(self.prefix[best] - left - x)) best = at;
	}
	return best;
}
