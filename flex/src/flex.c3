// Flex layout over a flat node array. The caller owns every array; nothing is allocated here.
module flex;
import std::math;

<* The main axis, along which a node places its children one after another. *>
enum Direction {
	ROW,
	COLUMN
}
<* Where children sit on the cross axis. STRETCH is first so it is the default, as in CSS. *>
enum Align {
	STRETCH,
	START,
	CENTER,
	END
}

<* Where children sit on the main axis. Ignored while any child grows. *>
enum Justify {
	START,
	CENTER,
	END,
	SPACE_BETWEEN
}

<* Space on each side of a box, as in CSS: top, right, bottom, left. *>
struct Edges {
	float top, right, bottom, left;
}

<* How a node sizes itself and lays out its children. *>
struct Style {
	Direction direction;
	Align align;
	Justify justify;
	float gap;
	Edges padding;
	// shortcut: no explicit auto/zero distinction, add one when a zero-size element is needed
	float width; // 0 = from content
	float height; // 0 = from content
	float grow;
	bool scroll; // the content scrolls inside: it does not size the node, which takes width, height, grow or stretch
}

<* Content size of a leaf, such as text, given the width available to it. *>
struct Size {
	float w, h;
}

<* Measures a leaf: `data` is the node's `data`, `max_width` the width its parent offers. *>
alias MeasureFn = fn Size(void* data, float max_width);

<* One element of the layout tree, stored in a flat array with its children. *>
struct Node {
	Style style;
	uint[] children; // indexes into the same node array
	MeasureFn measure; // leaves only; null = no content of its own
	void* data; // passed to `measure`
}

<* A box placed by `compute`, relative to the root box. *>
struct Rect {
	float x, y, w, h;
}

<*
 Lay out the tree under `root` inside a `width` x `height` box at the origin.
 @require out.len == nodes.len : "one rect per node"
 @require root < nodes.len
*>
fn void compute(Node[] nodes, uint root, float width, float height, Rect[] out) {
	measure(nodes, root, width, out);
	place(nodes, root, { 0, 0, width, height }, out);
}

// Bottom-up: content size of each node into out[i].w / out[i].h. `available` is the width the
// parent offers, which leaves that measure themselves (text) wrap to.
// shortcut: every child of a row is offered the whole row, so wrapped text in a row can overflow; split the width when flex shrink arrives
fn void measure(Node[] nodes, uint i, float available, Rect[] out) @private {
	Style* s = &nodes[i].style;
	float inner = (s.width > 0 ? s.width : available) - s.padding.left - s.padding.right;
	float main_sum = 0;
	float cross_max = 0;

	if (nodes[i].measure) {
		Size content = nodes[i].measure(nodes[i].data, inner);
		main_sum = s.direction == ROW ? content.w : content.h;
		cross_max = s.direction == ROW ? content.h : content.w;
	}

	foreach (c : nodes[i].children) {
		measure(nodes, c, inner, out);
		main_sum += main_of(s.direction, out[c]);
		cross_max = math::max(cross_max, cross_of(s.direction, out[c]));
	}
	if (nodes[i].children.len > 1) main_sum += s.gap * (float)(nodes[i].children.len - 1);

	float w = s.direction == ROW ? main_sum : cross_max;
	float h = s.direction == ROW ? cross_max : main_sum;
	if (s.scroll) {
		w = 0;
		h = 0;
	}
	out[i].w = s.width > 0 ? s.width : w + s.padding.left + s.padding.right;
	out[i].h = s.height > 0 ? s.height : h + s.padding.top + s.padding.bottom;
}

// Top-down: final rect of node i, then its children inside its padding.
fn void place(Node[] nodes, uint i, Rect rect, Rect[] out) @private {
	out[i] = rect;
	Style* s = &nodes[i].style;
	uint[] children = nodes[i].children;
	if (!children.len) return;

	Rect inner = {
		rect.x + s.padding.left,
		rect.y + s.padding.top,
		rect.w - s.padding.left - s.padding.right,
		rect.h - s.padding.top - s.padding.bottom
	};
	float inner_main = s.direction == ROW ? inner.w : inner.h;
	float inner_cross = s.direction == ROW ? inner.h : inner.w;

	float used = s.gap * (float)(children.len - 1);
	float grow_sum = 0;
	foreach (c : children) {
		used += main_of(s.direction, out[c]);
		grow_sum += nodes[c].style.grow;
	}
	float free = inner_main - used;

	float offset = 0;
	float between = s.gap;
	if (grow_sum <= 0 && free > 0) {
		switch (s.justify) {
			case START: break;
			case CENTER: offset = free / 2;
			case END: offset = free;
			case SPACE_BETWEEN: if (children.len > 1) between += free / (float)(children.len - 1);
		}
	}

	float pos = (s.direction == ROW ? inner.x : inner.y) + offset;
	foreach (c : children) {
		Style* cs = &nodes[c].style;
		float main = main_of(s.direction, out[c]);
		if (grow_sum > 0 && free > 0) main += free * cs.grow / grow_sum;

		float cross = cross_of(s.direction, out[c]);
		bool fixed_cross = (s.direction == ROW ? cs.height : cs.width) > 0;
		if (s.align == STRETCH && !fixed_cross) cross = inner_cross;
		float cross_pos;
		switch (s.align) {
			case STRETCH:
			case START: cross_pos = 0;
			case CENTER: cross_pos = (inner_cross - cross) / 2;
			case END: cross_pos = inner_cross - cross;
		}

		Rect r = s.direction == ROW ? { pos, inner.y + cross_pos, main, cross }
			: { inner.x + cross_pos, pos, cross, main };
		place(nodes, c, r, out);
		pos += main + between;
	}
}

fn float main_of(Direction d, Rect r) @private => d == ROW ? r.w : r.h;
fn float cross_of(Direction d, Rect r) @private => d == ROW ? r.h : r.w;
