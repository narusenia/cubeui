// The popup layer: elements laid out on their own, placed next to an anchor, drawn and hit above the tree.
module qbui;
import flex, std::math, std::collections::list;

<* Where a popup goes next to its anchor. *>
enum PopupSide {
	BELOW, // under the anchor, from its left edge; above it when there is no room below
	RIGHT, // beside the anchor, from its top edge; on its left when there is no room on the right
	COVER, // over the whole window, as large as it, for dialogs and the scrim behind them; the anchor is not used
	INSIDE, // inside the anchor, `gap` from its edges, at `align`: a corner of the window for notifications
}

<* How a popup is placed: next to its anchor, a box in the element it is made in. *>
struct Popup {
	float x, y, w, h; // the anchor, from the top-left corner of the element the popup is made in; w and h 0 = all of it
	PopupSide side;
	float gap; // logical pixels between the anchor and the popup
	bool in_window; // x and y are from the window's top-left corner instead, as for a menu at the pointer
	float[<2>] align; // INSIDE: where in the anchor, from 0 (left, top) through 0.5 (the middle) to 1 (right, bottom)
}

<*
 A popup inside the current element: laid out as large as its content, outside the flow, placed next to its anchor
 and kept inside the window, drawn above the whole tree and hit before it, and not cut by scroll regions around it.
 With `cx.on_dismiss` among the handlers, a press outside it or Escape sends that message, for completion lists,
 hover information, context menus and tooltips:
 `cx.@popup({ .side = BELOW, .gap = 4 }, MENU, cx.on_dismiss(&Editor.close_menu)) { ... };`
*>
macro void Cx.@popup(&self, Popup popup, Style style = { }, ...; @body()) {
	self.open(style, $$FILE, $$LINE);
	defer self.close(); // also when the body returns
	self.parent.popup = alloc::new(self.elements, Popup, popup);
	attach_all(self, ...$vaarg);
	@body();
}

// Lays out and places the popups under `e`, after the tree they are made in, in a `width` x `height` window.
fn void place_popups(Element* e, float width, float height, Allocator scratch, Fonts* fonts) @private {
	for (Element* c = e.first_child; c; c = c.next) {
		if (c.popup) place_popup(c, width, height, scratch, fonts);
		place_popups(c, width, height, scratch, fonts);
	}
}

fn void place_popup(Element* p, float width, float height, Allocator scratch, Fonts* fonts) @private {
	// a top-left aligned box the size of the window holds the popup, so it takes the size of its content
	uint count = 1;
	count_elements(p, &count);
	flex::Node[] nodes = alloc::new_array(scratch, flex::Node, count);
	flex::Rect[] rects = alloc::new_array(scratch, flex::Rect, count);
	Element*[] order = alloc::new_array(scratch, Element*, count);
	uint next = 1;
	if (p.popup.side == COVER) {
		p.style.w = width;
		p.style.h = height;
	}
	uint[] child = { to_nodes(p, nodes, order, &next, scratch, fonts) };
	nodes[0] = { .style = { .direction = COLUMN, .align = START, .justify = START }, .children = child };
	flex::compute(nodes, 0, width, height, rects);
	for (uint i = 1; i < count; i++) order[i].rect = rects[i];

	Popup* at = p.popup;
	flex::Rect a = at.in_window ? (flex::Rect) { 0, 0, width, height } : p.parent.rect;
	a = { a.x + at.x, a.y + at.y, at.w ?: math::max(0f, a.w - at.x), at.h ?: math::max(0f, a.h - at.y) };
	float w = p.rect.w;
	float h = p.rect.h;
	float x;
	float y;
	if (at.side == RIGHT) {
		x = a.x + a.w + at.gap;
		if (x + w > width && a.x - at.gap - w >= 0) x = a.x - at.gap - w;
		y = a.y;
	} else if (at.side == INSIDE) {
		x = a.x + at.gap + (a.w - 2 * at.gap - w) * at.align.x;
		y = a.y + at.gap + (a.h - 2 * at.gap - h) * at.align.y;
	} else {
		x = a.x;
		y = a.y + a.h + at.gap;
		if (y + h > height && a.y - at.gap - h >= 0) y = a.y - at.gap - h;
	}
	x = math::max(0f, math::min(x, width - w));
	y = math::max(0f, math::min(y, height - h));
	move(p, x - p.rect.x, y - p.rect.y);
	apply_moves(p);
}

// Draws the popups under `e` above everything drawn before, each after the popup it is made in.
fn void draw_popups(
	Element* e,
	List{Quad}* out,
	Element* hovered,
	Fonts* fonts,
	float scale,
	Element* pressed,
	Element* drop,
	Element* focused,
	float fade = 0 // of `e` and its ancestors, which popups under it fade with
) @private {
	for (Element* c = e.first_child; c; c = c.next) {
		if (c.popup) draw_list(c, out, hovered, fonts, scale, { .fade = fade }, pressed, drop, focused);
		float own = math::clamp(c.looked ? c.look.fade : c.style.fade, 0f, 1f);
		draw_popups(c, out, hovered, fonts, scale, pressed, drop, focused, 1 - (1 - fade) * (1 - own));
	}
}

// The topmost element at (x, y) in the popups under `e`, or null: popups drawn later are on top.
fn Element* hit_popups(Element* e, float x, float y) @private {
	Element* hit = null;
	for (Element* c = e.first_child; c; c = c.next) {
		if (c.popup) hit = hit_tree(c, x, y) ?: hit;
		hit = hit_popups(c, x, y) ?: hit;
	}
	return hit;
}

// The last popup under `e`, in drawing order, with an `on_dismiss` handler: the one Escape closes.
fn Element* top_dismissible(Element* e) @private {
	Element* top = null;
	for (Element* c = e.first_child; c; c = c.next) {
		if (c.popup && c.on && c.on.dismiss) top = c;
		top = top_dismissible(c) ?: top;
	}
	return top;
}

// The last popup under `e`, in drawing order, that covers the window (PopupSide.COVER); null when there is none.
fn Element* top_cover(Element* e) @private {
	Element* top = null;
	for (Element* c = e.first_child; c; c = c.next) {
		if (c.popup && c.popup.side == COVER) top = c;
		top = top_cover(c) ?: top;
	}
	return top;
}

// Whether `e` is inside the top popup that covers the window under `root`, or there is none: a dialog keeps the keys.
fn bool under_top_cover(Element* root, Element* e) @private {
	Element* modal = top_cover(root);
	for (; e && modal; e = e.parent) if (e == modal) return true;
	return !modal;
}

// Where keys and text start: the focused element, or the top popup that covers the window when the focus is behind it.
fn Element* keys_start(Element* root, Element* focused) @private {
	if (!root || under_top_cover(root, focused)) return focused;
	return top_cover(root);
}

// Sends `on_dismiss` of every popup under `e` that `hit`, the element a press landed on, is not inside; whether it
// sent any.
fn bool dismiss_outside(App* app, Element* e, Element* hit) @private {
	bool sent = false;
	for (Element* c = e.first_child; c; c = c.next) {
		if (c.popup && c.on && c.on.dismiss && !is_inside(hit, c)) {
			queue(app, *c.on.dismiss);
			sent = true;
		}
		if (dismiss_outside(app, c, hit)) sent = true;
	}
	return sent;
}

fn bool is_inside(Element* e, Element* ancestor) @private {
	for (; e; e = e.parent) if (e == ancestor) return true;
	return false;
}
