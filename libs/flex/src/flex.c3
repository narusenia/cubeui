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

<* Where one child sits on its parent's cross axis: PARENT, the default, takes the parent's `align`. *>
enum SelfAlign {
	PARENT,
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
	Edges margin; // space outside the box, kept from its siblings and its parent's padding
	float width; // 0 = from content, ZERO = 0; a set width never shrinks
	float height; // 0 = from content, ZERO = 0
	float min_width, max_width; // 0 = no limit; bounds content, grow, shrink and stretch
	float min_height, max_height;
	float grow;
	// the size along the parent's main axis to start from, over `width` or `height` and the content, before growing
	// and shrinking; 0 = not set, ZERO = start from 0. Children with the same basis and grow end the same size whatever
	// their content
	float basis;
	SelfAlign self_align; // over the parent's `align`, for this node alone
	bool scroll; // the content scrolls inside: it does not size the node, which takes width, height, grow or stretch
	bool overlay; // takes no room along the parent's main axis: the next sibling starts where it does, under it
	bool wrap; // a row puts the children that do not fit on further lines, `gap` apart, instead of shrinking them
}

<*
 A width, height or basis of exactly 0, where a plain 0 means "not set": negative zero, which compares equal to 0 but
 differs in its sign bit.
*>
const float ZERO = -0.0f;

<* Whether a width, height or basis is set: above 0, or ZERO. *>
fn bool is_set(float size) @inline => size > 0 || bitcast(size, uint) == 0x8000_0000;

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
// parent offers, which leaves that measure themselves (text) wrap to. A row whose children do not fit
// shrinks them here, so text wraps at its final width and the row takes the height that needs.
fn void measure(Node[] nodes, uint i, float available, Rect[] out) @private {
	Style* s = &nodes[i].style;
	float outer = is_set(s.width) ? s.width : clamp_size(available, s.min_width, s.max_width);
	float inner = outer - s.padding.left - s.padding.right;
	float main_sum = 0;
	float cross_max = 0;
	if (nodes[i].measure) {
		Size content = nodes[i].measure(nodes[i].data, inner);
		main_sum = s.direction == ROW ? content.w : content.h;
		cross_max = s.direction == ROW ? content.h : content.w;
	}

	uint[] children = nodes[i].children;
	foreach (c : children) {
		Style* cs = &nodes[c].style;
		measure(nodes, c, inner - cs.margin.left - cs.margin.right, out);
		if (is_set(cs.basis)) start_from_basis(nodes, s.direction, c, out);
	}
	bool wrapped = s.wrap && s.direction == ROW;
	if (s.direction == ROW && !s.scroll && !wrapped) shrink_row(nodes, children, inner - gaps(nodes, s, children), out);
	if (s.direction == ROW && !s.scroll && !wrapped) grow_row_heights(
		nodes,
		children,
		inner - gaps(nodes, s, children),
		out
	);
	if (wrapped) {
		Size lines = wrapped_size(nodes, s, children, inner, out);
		main_sum = math::max(main_sum, lines.w);
		cross_max = math::max(cross_max, lines.h);
	} else {
		foreach (c : children) {
			Style* cs = &nodes[c].style;
			if (!cs.overlay) main_sum += main_of(s.direction, out[c]) + main_margin(s.direction, cs);
			cross_max = math::max(cross_max, cross_of(s.direction, out[c]) + cross_margin(s.direction, cs));
		}
		main_sum += gaps(nodes, s, children);
	}

	float w = s.direction == ROW ? main_sum : cross_max;
	float h = s.direction == ROW ? cross_max : main_sum;
	if (s.scroll) {
		w = 0;
		h = 0;
	}
	out[i].w = is_set(s.width) ? s.width : clamp_size(w + s.padding.left + s.padding.right, s.min_width, s.max_width);
	out[i].h = is_set(s.height) ? s.height
		: clamp_size(h + s.padding.top + s.padding.bottom, s.min_height, s.max_height);
}

// Set the main size of child `c` of a node laid out in direction `d` to its basis; in a row it is measured again at
// that width, so its text wraps there.
fn void start_from_basis(Node[] nodes, Direction d, uint c, Rect[] out) @private {
	Style* s = &nodes[c].style;
	if (d == COLUMN) {
		out[c].h = clamp_size(s.basis, s.min_height, s.max_height);
		return;
	}
	float w = clamp_size(s.basis, s.min_width, s.max_width);
	measure(nodes, c, w, out);
	out[c].w = w;
}

// Children of a row that grow from a basis take their height at the width they will grow to, so the row is as high
// as they will be, not as at their basis; their widths stay at the basis until the row is placed.
fn void grow_row_heights(Node[] nodes, uint[] children, float room, Rect[] out) @private {
	bool grows;
	float used = 0;
	foreach (c : children) {
		Style* cs = &nodes[c].style;
		if (cs.overlay) continue;
		used += out[c].w + cs.margin.left + cs.margin.right;
		grows = grows || (cs.grow > 0 && is_set(cs.basis));
	}
	float free = room - used;
	if (!grows || free <= 0.01 || math::is_inf(free)) return;
	@pool() {
		float[] widths = mem::temp_array(float, children.len);
		foreach (k, c : children) widths[k] = out[c].w;
		grow(nodes, ROW, children, free, out); // measures those children again at their grown width
		foreach (k, c : children) out[c].w = widths[k];
	};
}

// Shrink the children of a row that do not fit in `room` (their margins included), in proportion to their
// widths, down to their min_width. Children with a set width keep it. Shrunk children are measured again at
// their new width.
fn void shrink_row(Node[] nodes, uint[] children, float room, Rect[] out) @private {
	float used = 0;
	foreach (c : children) if (!nodes[c].style.overlay) used += out[c].w + nodes[c].style.margin.left
		+ nodes[c].style.margin.right;
	float excess = used - room;

	// a child that reaches its min_width stops; the rest is shared again among the others
	for (sz round = 0; excess > 0.01 && round <= children.len; round++) {
		// each round pins one child or ends
		float shrinkable = 0;
		foreach (c : children) if (can_shrink(&nodes[c].style, out[c].w)) shrinkable += out[c].w;
		if (shrinkable <= 0) return;

		float taken = 0;
		foreach (c : children) {
			Style* cs = &nodes[c].style;
			if (!can_shrink(cs, out[c].w)) continue;
			float w = math::max(out[c].w - excess * out[c].w / shrinkable, cs.min_width);
			taken += out[c].w - w;
			measure(nodes, c, w, out);
			out[c].w = is_set(cs.basis) ? w : math::min(out[c].w, w); // a basis is not its content
		}
		excess -= taken;
	}
}

// The width of the widest line and the height of all lines when a wrapping row breaks `children` into lines `room` wide.
fn Size wrapped_size(Node[] nodes, Style* s, uint[] children, float room, Rect[] out) @private {
	Size size;
	for (sz from = 0; from < children.len;) {
		sz to = wrap_end(nodes, s, children, from, room, out);
		uint[] line = children[from:to - from];
		float width = gaps(nodes, s, line);
		float height = 0;
		foreach (c : line) {
			// overlays take no room along the line, but count in its height, as in a row that does not wrap
			height = math::max(height, out[c].h + cross_margin(ROW, &nodes[c].style));
			if (!nodes[c].style.overlay) width += out[c].w + main_margin(ROW, &nodes[c].style);
		}
		size.w = math::max(size.w, width);
		size.h += (from > 0 ? s.gap : 0) + height;
		from = to;
	}
	return size;
}

// Where the line of a wrapping row that starts at child `from` ends: after as many children as fit in `room`, and
// at least one.
fn sz wrap_end(Node[] nodes, Style* s, uint[] children, sz from, float room, Rect[] out) @private {
	float used = 0;
	bool placed = false;
	sz k = from;
	for (; k < children.len; k++) {
		Style* cs = &nodes[children[k]].style;
		if (cs.overlay) continue;
		float next = (placed ? used + s.gap : 0) + out[children[k]].w + main_margin(ROW, cs);
		if (placed && next > room + 0.01f) break;
		used = next;
		placed = true;
	}
	return k;
}

fn bool can_shrink(Style* s, float width) @private => !is_set(s.width) && !s.overlay && width > s.min_width;

fn float gaps(Node[] nodes, Style* s, uint[] children) @private {
	sz n = flow_count(nodes, children);
	return n > 1 ? s.gap * (float)(n - 1) : 0;
}

// The children that take room along the main axis: all but overlays.
fn sz flow_count(Node[] nodes, uint[] children) @private {
	sz n;
	foreach (c : children) if (!nodes[c].style.overlay) n++;
	return n;
}

fn float clamp_size(float size, float min, float max) @private {
	if (max > 0 && size > max) size = max;
	return math::max(size, min);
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
	if (!s.wrap || s.direction != ROW) {
		place_line(nodes, s, children, inner, out);
		return;
	}
	float y = inner.y;
	for (sz from = 0; from < children.len;) {
		sz to = wrap_end(nodes, s, children, from, inner.w, out);
		uint[] line = children[from:to - from];
		float height = 0;
		foreach (c : line) height = math::max(height, out[c].h + cross_margin(ROW, &nodes[c].style));
		place_line(nodes, s, line, { inner.x, y, inner.w, height }, out);
		y += height + s.gap;
		from = to;
	}
}

// Place `children` of a node with style `s` one after another in `inner`: one line of a wrapping row, or all of them.
fn void place_line(Node[] nodes, Style* s, uint[] children, Rect inner, Rect[] out) @private {
	float inner_main = s.direction == ROW ? inner.w : inner.h;
	float inner_cross = s.direction == ROW ? inner.h : inner.w;
	float used = gaps(nodes, s, children);
	float grow_sum = 0;
	foreach (c : children) {
		if (nodes[c].style.overlay) continue;
		used += main_of(s.direction, out[c]) + main_margin(s.direction, &nodes[c].style);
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
			case SPACE_BETWEEN:
				sz n = flow_count(nodes, children);
				if (n > 1) between += free / (float)(n - 1);
		}
	}

	if (grow_sum > 0 && free > 0) grow(nodes, s.direction, children, free, out);

	float pos = (s.direction == ROW ? inner.x : inner.y) + offset;
	foreach (c : children) {
		Style* cs = &nodes[c].style;
		Edges m = cs.margin;
		float main = main_of(s.direction, out[c]);

		float cross = cross_of(s.direction, out[c]);
		float cross_room = inner_cross - cross_margin(s.direction, cs);
		bool fixed_cross = is_set(s.direction == ROW ? cs.height : cs.width);
		Align align = aligned(s.align, cs.self_align);
		if (align == STRETCH && !fixed_cross) {
			cross = s.direction == ROW ? clamp_size(cross_room, cs.min_height, cs.max_height)
				: clamp_size(cross_room, cs.min_width, cs.max_width);
		}
		float cross_pos;
		switch (align) {
			case STRETCH:
			case START: cross_pos = 0;
			case CENTER: cross_pos = (cross_room - cross) / 2;
			case END: cross_pos = cross_room - cross;
		}

		Rect r = s.direction == ROW ? { pos + m.left, inner.y + m.top + cross_pos, main, cross }
			: { inner.x + m.left + cross_pos, pos + m.top, cross, main };
		place(nodes, c, r, out);
		if (!cs.overlay) pos += main + main_margin(s.direction, cs) + between;
	}
}

fn Align aligned(Align parent, SelfAlign own) @private {
	switch (own) {
		case PARENT: return parent;
		case STRETCH: return STRETCH;
		case START: return START;
		case CENTER: return CENTER;
		case END: return END;
	}
}

fn float main_margin(
	Direction d,
	Style* s
) @private => d == ROW ? s.margin.left + s.margin.right : s.margin.top + s.margin.bottom;

fn float cross_margin(
	Direction d,
	Style* s
) @private => d == ROW ? s.margin.top + s.margin.bottom : s.margin.left + s.margin.right;

// Share `free` among the growing children in out[c], by their grow; what a child at its max cannot take goes
// to the others.
fn void grow(Node[] nodes, Direction d, uint[] children, float free, Rect[] out) @private {
	for (sz round = 0; free > 0.01 && round <= children.len; round++) {
		// each round pins one child or ends
		float grow_sum = 0;
		foreach (c : children) if (can_grow(d, &nodes[c].style, out[c])) grow_sum += nodes[c].style.grow;
		if (grow_sum <= 0) break;

		float given = 0;
		foreach (c : children) {
			Style* cs = &nodes[c].style;
			if (!can_grow(d, cs, out[c])) continue;
			float main = main_of(d, out[c]);
			float grown = d == ROW ? clamp_size(main + free * cs.grow / grow_sum, cs.min_width, cs.max_width)
				: clamp_size(main + free * cs.grow / grow_sum, cs.min_height, cs.max_height);
			given += grown - main;
			if (d == ROW) {
				out[c].w = grown;
			} else {
				out[c].h = grown;
			}
		}
		free -= given;
	}
	if (d != ROW) return;
	// a child that started from its basis laid out its content at the basis: lay it out again at its grown width
	foreach (c : children) {
		Style* cs = &nodes[c].style;
		if (cs.grow <= 0 || cs.overlay || !is_set(cs.basis)) continue;
		float w = out[c].w;
		measure(nodes, c, w, out);
		out[c].w = w;
	}
}

fn bool can_grow(Direction d, Style* s, Rect r) @private {
	float max = d == ROW ? s.max_width : s.max_height;
	return s.grow > 0 && !s.overlay && (max <= 0 || main_of(d, r) < max);
}

fn float main_of(Direction d, Rect r) @private => d == ROW ? r.w : r.h;
fn float cross_of(Direction d, Rect r) @private => d == ROW ? r.h : r.w;
