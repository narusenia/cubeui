module qbui;
import qbui::message, qbui::entity, flex, std::math, std::time, std::collections::list;

<*
 The topmost element at (x, y) of the tree under `root`: in the popups first, then the deepest one, and the last drawn
 among overlapping siblings.
*>
fn Element* hit_test(Element* root, float x, float y) => hit_popups(root, x, y) ?: hit_tree(root, x, y);

// As hit_test, leaving popups out.
fn Element* hit_tree(Element* e, float x, float y) @private {
	if (e.style.pointer_events == NONE) return null;
	if (e.style.transforms()) {
		float[2] at = untransform(e, x, y); // in the element's own place, before it turned and scaled
		x = at[0];
		y = at[1];
	}
	bool inside = e.rect.contains(x, y);
	if (!inside && (e.style.clip || e.style.scroll)) return null; // its children are cut to it
	Element* hit = null;
	int hit_z = short::min;
	for (Element* c = e.first_child; c; c = c.next) {
		if (c.popup || c.style.z < hit_z) continue;
		Element* child_hit = hit_tree(c, x, y);
		if (!child_hit) continue;
		hit = child_hit; // drawn on top: a higher `z`, or a later sibling of the same
		hit_z = c.style.z;
	}
	if (hit) return hit;
	if (e.style.pointer_events == BOX_NONE) return null;
	return inside ? e : null;
}

<* Whether (x, y) is inside the rect; the right and bottom edges are outside. *>
fn bool flex::Rect.contains(&self, float x, float y) {
	return x >= self.x && y >= self.y && x < self.x + self.w && y < self.y + self.h;
}

<*
 The innermost element the left button is held down on, while the pointer is still over it (`hovered` or one of its
 ancestors); null otherwise. It and its ancestors show their pressed colors.
*>
fn Element* App.pressed_element(&self) {
	if (!self.window.press_hit) return null;
	for (Element* e = self.window.hovered; e; e = e.parent) if (e.key() == self.window.press_hit) return e;
	return null;
}

<*
 The background and border colors of this element with its hover and pressed colors applied where they hold, or its
 drop colors when it is `drop`, the target of a drag.
*>
fn Hover Element.state_colors(
	&self,
	Element* hovered,
	Element* pressed,
	Element* drop = null,
	Element* focused = null
) {
	Hover colors = { self.style.bg, self.style.border_color };
	if (self == drop) {
		if (self.style.drop_over.bg.a) colors.bg = self.style.drop_over.bg;
		if (self.style.drop_over.border_color.a) colors.border_color = self.style.drop_over.border_color;
		return colors;
	}
	Hover[2] states = { self.style.hover, self.style.pressed };
	Element*[2] at = { hovered, pressed };
	for (int i = 0; i < 2; i++) {
		if (!at[i] || !self.contains(at[i])) continue;
		if (states[i].bg.a) colors.bg = states[i].bg;
		if (states[i].border_color.a) colors.border_color = states[i].border_color;
	}
	if (self == focused) {
		if (self.style.focused.bg.a) colors.bg = self.style.focused.bg;
		if (self.style.focused.border_color.a) colors.border_color = self.style.focused.border_color;
	}
	return colors;
}

<* Whether this element is `other` or one of its ancestors. *>
fn bool Element.contains(&self, Element* other) {
	for (Element* p = other; p; p = p.parent) if (p == self) return true;
	return false;
}

<*
 DRAG where the topmost element at (x, y), or one of its ancestors, has `.drag`; NORMAL elsewhere, and over
 clickable elements inside a drag area, so buttons in a title bar still get their clicks.
*>
fn WindowArea App.window_area(&self, float x, float y) {
	Element* root = self.root_tree();
	if (root && thumb_at(root, x, y).scroll) return NORMAL;
	for (Element* e = root ? hit_test(root, x, y) : null; e; e = up_to_popup(e)) {
		if (clickable(
			e,
			LEFT_BUTTON
		) || clickable(e, RIGHT_BUTTON) || clickable(e, MIDDLE_BUTTON) || (e.on && e.on.pointer_down)) return NORMAL;
		if (e.style.drag) return DRAG;
	}
	return NORMAL;
}

fn WindowArea window_area(void* data, float x, float y) @private {
	Window* w = data;
	w.app.window = w;
	return w.app.window_area(x, y);
}

// The element that takes a press of `button`: the nearest one from `e` up with a handler for that button.
fn Element* clickable(Element* e, uint button) @private {
	for (Element* p = e; p; p = up_to_popup(p)) {
		if (!p.on) continue;
		if (button == LEFT_BUTTON && (p.on.click || p.on.double_click)) return p;
		if (button == RIGHT_BUTTON && p.on.right_click) return p;
		if (button == MIDDLE_BUTTON && p.on.middle_click) return p;
	}
	return null;
}

<* The OS's number of the left pointer button. *>
const uint LEFT_BUTTON = 1;
<* The middle pointer button, the wheel. *>
const uint MIDDLE_BUTTON = 2;
<* The right pointer button. *>
const uint RIGHT_BUTTON = 3;

<* Track hover, clicks and enter / leave; true when the window needs drawing again. *>
fn bool App.pointer(&self, Event event) {
	if (!(event.kind == POINTER_MOVE && self.window.relative)) {
		event.dx = event.x - self.window.pointer_x;
		event.dy = event.y - self.window.pointer_y;
	}
	bool ends_relative = self.window.relative && event.kind == POINTER_UP && event.button == self.window.held_button;
	self.window.pointer_x = event.x;
	self.window.pointer_y = event.y;
	$if DEBUG_TOOLS:
		if (self.picking && event.kind == POINTER_DOWN && pick(self, event.x, event.y)) return true;
	$endif
	bool thumb_changed = event.kind == POINTER_MOVE && hover_thumb(self, event.x, event.y);
	Element* root = self.root_tree();
	Element* hit = root ? hit_test(root, event.x, event.y) : null;
	// a press that closes a popup only closes it, as with the OS's menus: pressing the button that opened one closes
	// it instead of opening it again, and nothing under it scrolls or drags
	bool dismissed = event.kind == POINTER_DOWN && root && dismiss_outside(self, root, hit);
	if (!dismissed && drag_thumb(self, event)) return true;

	bool changed = hit != self.window.hovered;
	self.window.hovered = hit;
	if (changed) {
		enter_and_leave(self, root, hit);
		update_cursor(self);
	}

	if (!dismissed) pointer_to_handlers(self, event, root, hit);
	if (ends_relative) set_relative(self, false);
	if (!dismissed && track_drag(self, event, hit)) return true;

	// queued envelopes point into the element arena, which is only reset after messages are delivered
	switch (event.kind) {
		case POINTER_DOWN:
			// a middle press pans views that take keys too; a right press opens a menu and leaves the focus
			if ((event.button == LEFT_BUTTON || event.button == MIDDLE_BUTTON) && !dismissed) {
				focus_at(self, hit);
				self.window.press_hit = hit ? hit.key() : 0;
			}
			if (self.window.pressed_button) break; // another button is held for a click; that one decides
			Element* target = dismissed ? null : clickable(hit, event.button);
			self.window.pressed = target ? target.key() : 0;
			self.window.pressed_button = target ? event.button : 0;
		case POINTER_UP:
			Element* target = clickable(hit, event.button);
			if (target && event.button == self.window.pressed_button && target.key() == self.window.pressed) {
				Handlers* on = target.on;
				if (event.button == RIGHT_BUTTON) {
					queue(self, *on.right_click);
				} else if (event.button == MIDDLE_BUTTON) {
					queue(self, *on.middle_click);
				} else {
					if (on.click) queue(self, *on.click);
					if (on.double_click && event.clicks == 2) queue(self, *on.double_click);
				}
			}
			if (event.button == self.window.pressed_button) self.window.pressed_button = 0;
			if (event.button == LEFT_BUTTON) self.window.press_hit = 0;
		default:
			break;
	}
	return changed || thumb_changed || event.kind != POINTER_MOVE; // a press or release may change pressed colors
}

<*
 Queue `event` for the pointer handler of its kind: on the element a press was on, until that button goes up (also
 when that element has no handler of this kind); else on the innermost element under the pointer that has one. A
 handler that calls `cx.propagate()` passes the event to the next element up with a handler of its kind, such as a
 middle drag from a canvas's content to the pan and zoom view around it.
*>
fn void pointer_to_handlers(App* self, Event event, Element* root, Element* hit) @private {
	Element* held = self.window.held_key && root ? find_key(root, self.window.held_key) : null;
	if (!held) self.window.held_key = 0; // released, or gone from the tree
	if (event.kind == POINTER_DOWN && !held) {
		for (Element* e = hit; e && !held; e = up_to_popup(e)) {
			if (e.on && (e.on.pointer_down || e.on.pointer_move || e.on.pointer_up)) held = e;
		}
		self.window.held_key = held ? held.key() : 0;
		self.window.held_button = event.button;
	}

	Chain chain = { .arena = &self.message_arena };
	for (Element* e = held ?: hit; e; e = up_to_popup(e)) {
		EventHandler* handler = pointer_handler(e, event.kind);
		if (!handler) continue;
		PointerEvent pointer = {
			.kind = event.kind,
			.x = event.x - e.rect.x,
			.y = event.y - e.rect.y,
			.button = event.button,
			.clicks = event.clicks,
			.mods = event.mods,
			.dx = event.dx,
			.dy = event.dy,
		};
		chain.add(handler.envelope(&self.message_arena, &pointer));
	}
	if (chain.first) self.messages.push(*chain.first);
	if (event.kind == POINTER_UP && event.button == self.window.held_button) self.window.held_key = 0;
}

fn void set_relative(App* self, bool on) @private {
	if (self.window.relative == on || !self.window.surface) return; // without a backend the pointer is a test's
	self.window.relative = on;
	self.window.surface.set_relative_pointer(on);
}

<*
 Hide the pointer until the button held down now goes up, and keep sending the drag's moves with how far the pointer
 moved in `dx` and `dy`, past the edge of the screen; then the pointer shows again where the drag started. For a
 drag that changes a value, such as a scrubber's or a knob's. Ignored while no button is held on a pointer handler.
*>
fn void Cx.capture_pointer(&self) {
	if (!self.app.window.held_key) return;
	set_relative(self.app, true);
}

// The parent of `e` for pointer events, which do not go from a popup to the element it is made in.
fn Element* up_to_popup(Element* e) @private => e.popup ? null : e.parent;

// The handler of `e` for pointer events of `kind`, or null.
fn EventHandler* pointer_handler(Element* e, EventKind kind) @private {
	if (!e.on) return null;
	switch (kind) {
		case POINTER_DOWN: return e.on.pointer_down;
		case POINTER_MOVE: return e.on.pointer_move;
		case POINTER_UP: return e.on.pointer_up;
		default: return null;
	}
}

<*
 A scroll bar thumb held down by the pointer. `scroll` belongs to the entity at `entity`; the drag ends when
 that entity is released.
*>
struct ThumbDrag @private {
	Scroll* scroll; // null = no drag
	uint entity;
	uint generation;
	bool vertical;
	float start_pointer; // pointer position along the thumb's axis at the press
	float start_scroll;
	float per_pixel; // content pixels per pointer pixel
}

<* Start, follow or end a drag of a scroll bar thumb; true when the event belonged to one. *>
fn bool drag_thumb(App* self, Event event) @private {
	ThumbDrag* drag = &self.window.thumb_drag;
	if (drag.scroll) {
		entity::Slot* slot = &self.entities.slots[drag.entity];
		if (!slot.live || slot.generation != drag.generation) {
			drag.scroll = null;
			return false;
		}
		float along = drag.vertical ? event.y : event.x;
		float* position = drag.vertical ? &drag.scroll.y : &drag.scroll.x;
		float max = drag.vertical ? drag.scroll.max_y : drag.scroll.max_x;
		*position = math::clamp(drag.start_scroll + (along - drag.start_pointer) * drag.per_pixel, 0f, max);
		slot.dirty = true; // its render may show the position
		if (event.kind == POINTER_UP && event.button == LEFT_BUTTON) drag.scroll = null;
		return true;
	}

	if (self.window.track_hold.held) {
		if (event.kind == POINTER_MOVE) self.window.track_hold.x = event.x; // it pages toward the pointer
		if (event.kind == POINTER_MOVE) self.window.track_hold.y = event.y;
		if (event.kind == POINTER_UP && event.button == LEFT_BUTTON) self.window.track_hold = { };
		return true;
	}

	Element* root = self.root_tree();
	if (event.kind != POINTER_DOWN || event.button != LEFT_BUTTON || !root) return false;
	ThumbDrag found = thumb_at(root, event.x, event.y);
	if (!found.scroll) {
		if (!page_at(self, root, event.x, event.y)) return false;
		self.window.pressed_button = 0;
		self.window.track_hold = {
			true,
			event.x,
			event.y,
			self.now() + TRACK_REPEAT_DELAY
		}; // the frame time may be long ago
		return true;
	}
	*drag = found;
	drag.generation = self.entities.slots[drag.entity].generation;
	self.window.pressed_button = 0;
	return true;
}

// The drag that a press at (x, y) would start: the innermost scroll region under it whose thumb contains the point.
fn ThumbDrag thumb_at(Element* root, float x, float y) @private {
	for (Element* e = hit_test(root, x, y); e; e = up_to_popup(e)) {
		Scroll* scroll = e.style.scroll;
		if (!scroll) continue;
		Thumbs thumbs = scroll_thumbs(e);
		if (thumbs.vertical.w && thumbs.vertical.contains(x, y)) {
			float travel = e.rect.h - 2 * SCROLL_BAR_GAP - thumbs.vertical.h;
			if (scroll.max_x > 0) travel -= thumbs.vertical.w + SCROLL_BAR_GAP;
			return { scroll, e.entity, 0, true, y, scroll.y, travel > 0 ? scroll.max_y / travel : 0 };
		}
		if (thumbs.horizontal.w && thumbs.horizontal.contains(x, y)) {
			float travel = e.rect.w - 2 * SCROLL_BAR_GAP - thumbs.horizontal.w;
			if (scroll.max_y > 0) travel -= thumbs.horizontal.h + SCROLL_BAR_GAP;
			return { scroll, e.entity, 0, false, x, scroll.x, travel > 0 ? scroll.max_x / travel : 0 };
		}
	}
	return { };
}

<* A press held on a scroll bar's track. *>
struct TrackHold @private {
	bool held;
	float x, y; // the pointer
	Duration next; // when it pages again
}

<* How long a press on a scroll bar's track is held before it pages again. *>
const Duration TRACK_REPEAT_DELAY = ms(400);

<* How often a press held on a scroll bar's track pages after TRACK_REPEAT_DELAY. *>
const Duration TRACK_REPEAT_EVERY = ms(50);

// Page again while a press is held on a track of window `w`, until the thumb reaches the pointer.
fn void step_track_hold(App* self, Window* w) @private {
	TrackHold* hold = &w.track_hold;
	if (!hold.held || self.time < hold.next) return;
	Window* current = self.window;
	self.window = w;
	Element* root = self.root_tree();
	if (root) (void)page_at(self, root, hold.x, hold.y);
	hold.next = self.time + TRACK_REPEAT_EVERY;
	self.window = current;
}

// Note the thumb under (x, y) in its Scroll, to draw it darker; true when that changed.
fn bool hover_thumb(App* self, float x, float y) @private {
	Element* root = self.root_tree();
	ThumbDrag found = root ? thumb_at(root, x, y) : { };
	ThumbDrag* last = &self.window.thumb_hover;
	char side = found.scroll ? (found.vertical ? 1 : 2) : 0;
	if (found.scroll == last.scroll && (!found.scroll || found.scroll.hover == side)) return false;
	if (last.scroll) {
		entity::Slot* slot = &self.entities.slots[last.entity];
		if (slot.live && slot.generation == last.generation) last.scroll.hover = 0; // else it went with its entity
	}
	if (found.scroll) {
		found.generation = self.entities.slots[found.entity].generation;
		found.scroll.hover = side;
	}
	*last = found;
	return true;
}

<* How far an arrow key scrolls, in logical pixels; a page is the region's size less this. *>
const float SCROLL_LINE = 40;

// A press on a scroll bar's track, beside its thumb, scrolls one page toward the press. True when it was on a track.
fn bool page_at(App* self, Element* root, float x, float y) @private {
	for (Element* e = hit_test(root, x, y); e; e = up_to_popup(e)) {
		if (!e.style.scroll) continue;
		Thumbs thumbs = scroll_thumbs(e);
		flex::Rect v = thumbs.vertical;
		flex::Rect h = thumbs.horizontal;
		// each track runs along its side up to the corner the other one leaves; on the thumb, a held press stops
		if (v.w && x >= v.x && x < v.x + v.w && y >= e.rect.y && y < (h.w ? h.y : e.rect.y + e.rect.h)) {
			if (y < v.y || y >= v.y + v.h) (void)scroll_region(self, e, 0, (y < v.y ? -1 : 1) * page(e.rect.h));
			return true;
		}
		if (h.w && y >= h.y && y < h.y + h.h && x >= e.rect.x && x < (v.w ? v.x : e.rect.x + e.rect.w)) {
			if (x < h.x || x >= h.x + h.w) (void)scroll_region(self, e, (x < h.x ? -1 : 1) * page(e.rect.w), 0);
			return true;
		}
	}
	return false;
}

fn float page(float size) @private => math::max(size - SCROLL_LINE, size / 2);

<* Move scroll region `e` by (dx, dy), clamped to its content, and render its entity again. True when it moved. *>
fn bool scroll_region(App* self, Element* e, float dx, float dy) @private {
	Scroll* scroll = e.style.scroll;
	float x = math::clamp(scroll.x + dx, 0f, scroll.max_x);
	float y = math::clamp(scroll.y + dy, 0f, scroll.max_y);
	if (x == scroll.x && y == scroll.y) return false;
	scroll.x = x;
	scroll.y = y;
	self.entities.slots[e.entity].dirty = true; // its render may show the position
	return true;
}

<*
 Scroll with the keyboard: arrows by SCROLL_LINE, Page Up / Page Down and Space (Shift+Space back) by a page,
 Home / End to the ends. It moves the innermost scroll region under the pointer that can move, else the first in the
 window's tree that can. True when one moved.
*>
fn bool scroll_key(App* self, Event event) @private {
	Element* root = self.root_tree();
	if (!root || event.kind != KEY_DOWN) return false;
	Modifiers m = event.mods;
	if (m.ctrl || m.alt || m.cmd) return false;

	for (Element* e = hit_test(root, self.window.pointer_x, self.window.pointer_y); e; e = up_to_popup(e)) {
		if (e.style.scroll && scroll_by_key(self, e, event)) return true;
	}
	return scroll_first_by_key(self, root, event);
}

// Move scroll region `e` as the key of `event` asks; true when it moved.
fn bool scroll_by_key(App* self, Element* e, Event event) @private {
	float big = 1e9;
	switch (event.key) {
		case UP: return scroll_region(self, e, 0, -SCROLL_LINE);
		case DOWN: return scroll_region(self, e, 0, SCROLL_LINE);
		case LEFT: return scroll_region(self, e, -SCROLL_LINE, 0);
		case RIGHT: return scroll_region(self, e, SCROLL_LINE, 0);
		case PAGE_UP: return scroll_region(self, e, 0, -page(e.rect.h));
		case PAGE_DOWN: return scroll_region(self, e, 0, page(e.rect.h));
		case SPACE: return scroll_region(self, e, 0, (event.mods.shift ? -1 : 1) * page(e.rect.h));
		case HOME: return scroll_region(self, e, 0, -big);
		case END: return scroll_region(self, e, 0, big);
		default: return false;
	}
}

// The first scroll region under `e`, depth first, that the key moves; true when one moved.
fn bool scroll_first_by_key(App* self, Element* e, Event event) @private {
	if (e.style.scroll && scroll_by_key(self, e, event)) return true;
	for (Element* c = e.first_child; c; c = c.next) {
		if (scroll_first_by_key(self, c, event)) return true;
	}
	return false;
}

<* The cursor of the hovered element: its own, else the nearest ancestor's, else DEFAULT. *>
fn Cursor hovered_cursor(App* self) @private {
	for (Element* e = self.window.hovered; e; e = e.parent) if (e.style.cursor != DEFAULT) return e.style.cursor;
	return DEFAULT;
}

<* Tell the backend the hovered element's cursor when it changed. *>
fn void update_cursor(App* self) @private {
	Cursor cursor = hovered_cursor(self);
	if (cursor == self.window.cursor || !self.window.surface) return;
	self.window.cursor = cursor;
	self.window.surface.set_cursor(cursor);
}

// Queue `leave` and `hover(false)` for handlers no longer under the pointer, and `enter` and `hover(true)` for new
// ones, outermost first.
fn void enter_and_leave(App* self, Element* root, Element* hit) @private {
	@pool() {
		List{ulong} keys;
		keys.tinit();
		List{Element*} entered;
		entered.tinit();
		for (Element* e = hit; e; e = e.parent) {
			if (!e.on || !(e.on.enter || e.on.leave || e.on.hover)) continue;
			ulong key = e.key();
			keys.push(key);
			if (!self.window.hover_keys.contains(key)) entered.push(e);
		}
		if (!entered.len() && keys.len() == self.window.hover_keys.len()) return; // the same handlers

		foreach (i, key : self.window.hover_keys) {
			if (keys.contains(key)) continue;
			Element* gone = root ? find_key(root, key) : null;
			if (!gone) {
				// it left the tree: the leave it had when last hovered; `on_hover` needs the element, so it gets none
				Envelope leave = self.window.hover_leaves[i];
				if (leave.deliver) queue(self, leave);
				continue;
			}
			if (gone.on.leave) queue(self, *gone.on.leave);
			bool over = false;
			if (gone.on.hover) self.messages.push(gone.on.hover.envelope(&self.message_arena, &over));
		}
		for (sz i = entered.len(); i > 0; i--) {
			Handlers* on = entered[i - 1].on;
			if (on.enter) queue(self, *on.enter);
			bool over = true;
			if (on.hover) self.messages.push(on.hover.envelope(&self.message_arena, &over));
		}

		self.window.hover_keys.clear();
		foreach (key : keys) self.window.hover_keys.push(key);
		free_leaves(self.window);
		for (Element* e = hit; e; e = e.parent) {
			if (!e.on || !(e.on.enter || e.on.leave || e.on.hover)) continue;
			Envelope leave = e.on.leave ? *e.on.leave : { };
			leave.next = null; // propagation is not kept past the tree
			if (leave.size) {
				// a copy in the App's allocator; `size` stays set, so it is copied again when queued, and freed here
				void* copy = alloc::malloc(self.allocator, leave.size);
				mem::copy(copy, leave.msg, leave.size);
				leave.msg = copy;
			}
			self.window.hover_leaves.push(leave);
		}
	};
}

// Free the leave envelopes kept for the hovered elements of `w`.
fn void free_leaves(Window* w) @private {
	foreach (leave : w.hover_leaves) if (leave.size) alloc::free(w.app.allocator, leave.msg);
	w.hover_leaves.clear();
}

fn Element* find_key(Element* e, ulong key) @private {
	if (e.on && e.key() == key) return e;
	for (Element* c = e.first_child; c; c = c.next) {
		Element* found = find_key(c, key);
		if (found) return found;
	}
	return null;
}

<*
 Queue the event for the innermost `on_scroll` handler under the pointer; without one, scroll the innermost scroll
 region under the pointer that can still move by the event's amount, clamped to its content, and render the entity
 that made the region again. True when a handler got it or a region moved.
*>
fn bool App.scroll(&self, Event event) {
	Element* root = self.root_tree();
	if (!root) return false;

	Element* hit = hit_test(root, event.x, event.y);
	for (Element* e = hit; e; e = up_to_popup(e)) {
		if (!e.on || !e.on.scroll) continue;
		ScrollEvent wheel = { event.dx, event.dy, event.x - e.rect.x, event.y - e.rect.y };
		self.messages.push(e.on.scroll.envelope(&self.message_arena, &wheel));
		return true;
	}
	for (Element* e = hit; e; e = up_to_popup(e)) {
		if (e.style.scroll && scroll_region(self, e, event.dx, event.dy)) return true;
	}
	return false;
}

<*
 Queue a KEY_DOWN or KEY_UP event for the key handlers from the focused element up, or from the window's root element
 when nothing has the focus: at each element its matching `on_key` chords, then its `on_key_down` or `on_key_up`. The
 first one gets it, and the next only when it calls `cx.propagate()`. A key that no handler takes runs the menu bar item
 whose chord it is, or scrolls the window.
 Tab and Shift+Tab move the focus instead while the window has focusable elements. True when something changed.
*>
fn bool App.key(&self, Event event) {
	Modifiers m = event.mods;
	Element* focused = self.focused_element(self.root_tree());
	bool typed = focused && focused.style.takes_tab && under_top_cover(self.root_tree(), focused);
	if (event.key == TAB && m.ctrl == typed && !m.alt && !m.cmd) {
		if (event.kind == KEY_DOWN && focus_next(self, m.shift)) return true;
		if (event.kind == KEY_UP && has_focusable(self)) return false; // its press moved the focus
	}

	Element* root = self.root_tree();
	if (event.kind == KEY_DOWN && event.key == ESCAPE && self.drag.moving) {
		end_drag(self); // the dragged value goes nowhere
		return true;
	}
	if (root && event.kind == KEY_DOWN && event.key == ESCAPE) {
		Element* popup = top_dismissible(root);
		if (popup) {
			queue(self, *popup.on.dismiss);
			return true;
		}
	}
	Element* start = keys_start(root, self.focused_element(root));
	KeyEvent key = { .key = event.key, .mods = event.mods, .down = event.kind == KEY_DOWN, .repeat = event.repeat };
	Chain chain = { .arena = &self.message_arena };
	for (Element* e = start ? start : root; e; e = e.parent) {
		if (!e.on) continue;
		for (KeyBinding* b = e.on.keys; b; b = b.next) if (b.envelope && b.chord.matches(key)) chain.add(*b.envelope);
		EventHandler* handler = key.down ? e.on.key_down : e.on.key_up;
		if (handler) chain.add(handler.envelope(&self.message_arena, &key));
	}
	Envelope* menu = menu_key(self, event);
	if (menu) chain.add(*menu);
	if (!chain.first) return scroll_key(self, event);

	int index = self.root_entity();
	if (key.down && index >= 0) {
		entity::Slot* slot = &self.entities.slots[index];
		chain.add(
			{
				.index = (uint)index,
				.generation = slot.generation,
				.type = slot.value.type,
				.deliver = &scroll_by_key_message,
				.label = "scroll by key",
				.msg = alloc::clone(&self.message_arena, event),
			}
		);
	}
	self.messages.push(*chain.first);
	return true;
}

// The last link of a key chain: the key scrolls the window, as one that no handler takes.
fn void scroll_by_key_message(void* entity, Cx* cx, void* event) @private {
	(void)scroll_key(cx.app, *(Event*)event);
	cx.skip_render(); // scrolling marks the entity of the region
}

<* Envelopes linked in the message arena, each delivered when the one before it calls `cx.propagate()`. *>
struct Chain @private {
	Allocator arena;
	Envelope* first;
	Envelope* last;
}

<* Copy `e` into the arena and link it after the last one. *>
fn void Chain.add(&self, Envelope e) {
	Envelope* copy = alloc::clone(self.arena, owned(e, self.arena));
	if (self.last) {
		self.last.next = copy;
	} else {
		self.first = copy;
	}
	self.last = copy;
}
