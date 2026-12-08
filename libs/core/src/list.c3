// Lists that render only the rows inside their viewport.
module qbui;
import std::math, std::collections::list;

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
	defer self.close(); // also when a row's body returns
	attach_all(self, ...$vaarg);
	if (rows[0] > 0) self.box({ .h = (float)rows[0] * row_height });
	for (sz row = rows[0]; row < rows[1]; row++) {
		self.open({ .h = row_height, .flex = COLUMN, .key = (ulong)row + 1 }, $$FILE, $$LINE);
		defer self.close(); // also when the body returns
		@body(row);
	}
	if (rows[1] < count) self.box({ .h = (float)(count - rows[1]) * row_height });
}

<*
 The heights of a list's rows, with the top of any row and the row at any height found in logarithmic time. Make one
 with `init`, free it with `free`.
*>
struct RowHeights {
	List{float} heights;
	List{float} tree; // a Fenwick tree over `heights`, counted from 1
}

<* An empty list of heights whose memory comes from `allocator`. *>
fn void RowHeights.init(&self, Allocator allocator) {
	self.heights.init(allocator);
	self.tree.init(allocator);
}

<* Frees the heights. *>
fn void RowHeights.free(&self) {
	self.heights.free();
	self.tree.free();
}

<* Rows in the list. *>
fn sz RowHeights.len(&self) => self.heights.len();

<* `count` rows, each `height` high. *>
fn void RowHeights.reset(&self, sz count, float height) {
	self.heights.clear();
	self.tree.clear();
	self.tree.push(0);
	for (sz i = 0; i < count; i++) {
		self.heights.push(height);
		self.tree.push(height);
	}
	// build in linear time: each node passes its sum on to its parent
	for (sz i = 1; i <= count; i++) {
		sz parent = i + (i & -i);
		if (parent <= count) self.tree[parent] += self.tree[i];
	}
}

<*
 The height of row `row`.
 @require row >= 0 && row < self.len()
*>
fn float RowHeights.height(&self, sz row) => self.heights[row];

<*
 Makes row `row` `height` high.
 @require row >= 0 && row < self.len()
*>
fn void RowHeights.set(&self, sz row, float height) {
	float change = height - self.heights[row];
	if (!change) return;
	self.heights[row] = height;
	for (sz i = row + 1; i < self.tree.len(); i += i & -i) self.tree[i] += change;
}

<*
 The top of row `row`: the height of the rows before it; `len()` gives the height of them all.
 @require row >= 0 && row <= self.len()
*>
fn float RowHeights.top(&self, sz row) {
	float sum = 0;
	for (sz i = row; i > 0; i -= i & -i) sum += self.tree[i];
	return sum;
}

<* The row at height `y`: the last one whose top is at or above it; 0 for an empty list. *>
fn sz RowHeights.row_at(&self, float y) {
	sz count = self.len();
	sz row = 0; // rows whose bottom is at or above y
	sz step = 1;
	while (step * 2 <= count) step *= 2;
	for (; step > 0; step /= 2) {
		if (row + step <= count && self.tree[row + step] <= y) {
			row += step;
			y -= self.tree[row];
		}
	}
	return math::min(row, math::max(count - 1, (sz)0));
}

<*
 A scrolling column of rows as high as `rows` says, that renders only the rows in view; the body renders row `row`.
 As `@uniform_list`, for rows of different heights, such as lines that wrap: the caller measures the rows it renders
 and keeps `rows` up to date.
*>
macro void Cx.@list(&self, Scroll* scroll, RowHeights* rows, Style style = { }, ...; @body(sz row)) {
	style.scroll = scroll;
	style.flex = COLUMN;
	style.gap = 0;
	float view = scroll.view_h > 0 ? scroll.view_h : LIST_FIRST_VIEW;
	float top = style.layout().padding.top;
	sz count = rows.len();
	sz first = count ? rows.row_at(math::max(scroll.y - top, 0f)) : 0;
	sz last = first;
	while (last < count && rows.top(last) < scroll.y - top + view) last++;

	self.open(style, $$FILE, $$LINE);
	defer self.close(); // also when a row's body returns
	attach_all(self, ...$vaarg);
	if (first > 0) self.box({ .h = rows.top(first) });
	for (sz row = first; row < last; row++) {
		self.open({ .h = rows.height(row), .flex = COLUMN, .key = (ulong)row + 1 }, $$FILE, $$LINE);
		defer self.close(); // also when the body returns
		@body(row);
	}
	if (last < count) self.box({ .h = rows.top(count) - rows.top(last) });
}
