// Lists that render only the rows inside their viewport.
module qbui;
import std::math;

<*
 Height a uniform list fills before its first layout tells it its size, in logical pixels: as tall as a large window,
 so the first frame shows no gap.
*>
const float LIST_FIRST_VIEW = 2000;

<*
 The rows a list of `count` rows, each `row_height` high, shows through a viewport `view` high scrolled to `y`, with
 `top` of padding above the first row: the first row and one past the last.
*>
fn sz[2] visible_rows(sz count, float row_height, float y, float view, float top) {
	sz first = (sz)math::clamp(math::floor((y - top) / row_height), 0f, (float)count);
	sz last = (sz)math::clamp(math::ceil((y - top + view) / row_height), (float)first, (float)count);
	return { first, last };
}

<*
 A scrolling column of `count` rows, each `row_height` high, that renders only the rows in view; the body renders row
 `row` (`cx.@uniform_list(&self.scroll, lines.len, 20; sz row) { cx.text(lines[row]); };`). Each row is placed in a box
 `row_height` high, and space stands in for the rows out of view so the scroll bar covers all of them. The style
 sets the region's size, padding and look; its `gap` and `flex` are not used. Handlers go after the style.
*>
macro void Cx.@uniform_list(&self, Scroll* scroll, sz count, float row_height, Style style = { }, ...; @body(sz row)) {
	style.scroll = scroll;
	style.flex = COLUMN;
	style.gap = 0;
	float view = scroll.view_h > 0 ? scroll.view_h : LIST_FIRST_VIEW;
	sz[2] rows = visible_rows(count, row_height, scroll.y, view, style.layout().padding.top);

	self.open(style, $$FILE, $$LINE);
	attach_all(self, ...$vaarg);
	if (rows[0] > 0) self.box({ .h = (float)rows[0] * row_height });
	for (sz row = rows[0]; row < rows[1]; row++) {
		self.open({ .h = row_height, .flex = COLUMN, .key = (ulong)row + 1 }, $$FILE, $$LINE);
		@body(row);
		self.close();
	}
	if (rows[1] < count) self.box({ .h = (float)(count - rows[1]) * row_height });
	self.close();
}
