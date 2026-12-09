// Drag and drop: values carried by dragged elements to the `on_drop` handlers that take their type, and files
// dropped from the system.
module qbui;
import flex, std::collections::list, std::math;

<*
 How far the pointer moves with the button down before a press on a draggable element becomes a drag, in logical pixels.
*>
const float DRAG_THRESHOLD = 4;

<* How much the copy of a dragged element that follows the pointer fades: 0 = opaque, 1 = invisible. *>
const float DRAG_FADE = 0.4;

<* A press on a draggable element, and the drag it became once the pointer moved. *>
struct Drag {
	ulong source; // key of the dragged element; 0 = none
	Window* window; // the window the press was in
	float start_x, start_y; // the pointer at the press
	bool moving; // the pointer moved past DRAG_THRESHOLD
	typeid type;
	char[] value; // a copy in the App's allocator
	ulong target; // key of the element under the pointer that takes the value; 0 = none
	bool scrolling; // the pointer is near the edge of a scroll region, which moves on every frame
}

<* How near the edge of a scroll region a drag scrolls it, in logical pixels. *>
const float DRAG_SCROLL_EDGE = 24;

<* How far a drag at the very edge of a scroll region scrolls it in a frame, in logical pixels; less further in. *>
const float DRAG_SCROLL_STEP = 12;

<*
 Follow a press on a draggable element and the drag it becomes; true when the event belonged to a moving drag, so it
 is no click. On the release over an element whose `on_drop` takes the value, queue the value for it.
*>
fn bool track_drag(App* self, Event event, Element* hit) @private {
	Drag* d = &self.drag;
	switch (event.kind) {
		case POINTER_DOWN:
			if (event.button != LEFT_BUTTON || d.source) return false;
			for (Element* e = hit; e; e = up_to_popup(e)) {
				if (!e.on || !e.on.drag) continue;
				*d = {
					.source = e.key(),
					.window = self.window,
					.start_x = event.x,
					.start_y = event.y,
					.type = e.on.drag.type
				};
				sz len = e.on.drag.bytes.len;
				d.value = ((char*)alloc::malloc(
					self.allocator,
					len
				))[:len]; // aligned for any value, unlike a char array
				d.value[..] = e.on.drag.bytes[..];
				break;
			}
			return false;
		case POINTER_MOVE:
			if (!d.source) return false;
			if (!d.moving) {
				if (math::abs(event.x - d.start_x) + math::abs(event.y - d.start_y) < DRAG_THRESHOLD) return false;
				d.moving = true;
				self.window.pressed_button = 0; // no click on the release
				self.window.press_hit = 0;
				render_all(self); // views may show drop targets while it lasts (`cx.dragging`)
			}
			Element* target = drop_target(hit, d.type);
			ulong key = target ? target.key() : 0;
			if (key != d.target) render_all(self); // for `cx.drop_target`
			d.target = key;
			d.scrolling = drag_scroll(self, hit, event.x, event.y);
			return true;
		case POINTER_UP:
			if (!d.source || event.button != LEFT_BUTTON) return false;
			bool moved = d.moving;
			Element* target = moved ? drop_target(hit, d.type) : null;
			if (target) self.messages.push(target.on.drop.envelope(&self.message_arena, d.value.ptr));
			end_drag(self);
			return moved;
		default:
			return false;
	}
}

<* Scroll on while a moving drag rests near the edge of a scroll region; once a frame. *>
fn void step_drag_scroll(App* self) @private {
	Drag* d = &self.drag;
	if (!d.moving || !d.scrolling) return;
	Window* current = self.window;
	self.window = d.window;
	Element* root = self.root_tree();
	float x = d.window.pointer_x;
	float y = d.window.pointer_y;
	d.scrolling = root && drag_scroll(self, hit_test(root, x, y), x, y);
	self.window = current;
}

// Scroll the innermost scroll region around `hit` that (x, y) is near the edge of and can still move; true when one did.
fn bool drag_scroll(App* self, Element* hit, float x, float y) @private {
	// shortcut: steps are per frame, not per second, so the speed follows the frame rate
	for (Element* e = hit; e; e = up_to_popup(e)) {
		if (!e.style.scroll) continue;
		flex::Rect r = e.rect;
		float dx = edge_step(x - r.x, r.x + r.w - x);
		float dy = edge_step(y - r.y, r.y + r.h - y);
		if ((dx || dy) && scroll_region(self, e, dx, dy)) return true;
	}
	return false;
}

// The step toward the nearer edge when the pointer is `before` and `after` pixels in from the two edges, else 0.
fn float edge_step(float before, float after) @private {
	if (before < DRAG_SCROLL_EDGE && before <= after) return -DRAG_SCROLL_STEP * (1 - math::max(
		before,
		0f
	) / DRAG_SCROLL_EDGE);
	if (after < DRAG_SCROLL_EDGE) return DRAG_SCROLL_STEP * (1 - math::max(after, 0f) / DRAG_SCROLL_EDGE);
	return 0;
}

<* Forget the drag and free its value. *>
fn void end_drag(App* self) @private {
	if (self.drag.moving) render_all(self); // drop targets shown while it lasted go
	if (self.drag.value.ptr) alloc::free(self.allocator, self.drag.value.ptr);
	self.drag = { };
}

<*
 Whether a drag that carries a value of `$Type` is moving, such as to show drop targets only then; the views render
 again when it starts and ends.
*>
macro bool Cx.dragging(&self, $Type) => self.app.drag.moving && self.app.drag.type == $Type::typeid;

<*
 Whether the element just placed, the last one in the element being built, is where the moving drag would drop, such
 as to show what a drop there does beyond the element; the views render again when that place changes.
*>
fn bool Cx.drop_target(&self) {
	Element* e = self.parent ? self.parent.last_child : null;
	return e && self.app.drag.moving && self.app.drag.target && e.key() == self.app.drag.target;
}

// Render every live view again on the next frame; memos and effects follow only what they read.
fn void render_all(App* self) @private {
	foreach (&slot : self.entities.slots) if (slot.live && slot.render) slot.dirty = true;
}

// The innermost element from `e` up whose `on_drop` takes values of `type`.
fn Element* drop_target(Element* e, typeid type) @private {
	for (; e; e = up_to_popup(e)) if (e.on && e.on.drop && e.on.drop.event_type == type) return e;
	return null;
}

<* The element a moving drag would drop on, for its `.drop_over` colors; null when there is none. *>
fn Element* App.drop_element(&self, Element* root) {
	return self.drag.target && root ? find_key(root, self.drag.target) : null;
}

<* Draw a translucent copy of the dragged element where the pointer has moved it, over everything else. *>
fn void draw_drag(App* self, Element* root, List{Quad}* out, float scale) @private {
	if (!self.drag.moving || !root) return;
	Element* source = find_key(root, self.drag.source);
	if (!source) return;
	float dx = self.window.pointer_x - self.drag.start_x;
	float dy = self.window.pointer_y - self.drag.start_y;
	move(source, dx, dy);
	draw_list(source, out, null, &self.fonts, scale, { .fade = DRAG_FADE });
	move(source, -dx, -dy);
}

<*
 Collect a file dropped from the system (FILE_DROP), and on FILE_DROP_END hand the files as `Paths` to the innermost
 element under the drop whose `on_drop` takes them. True when a message was queued.
*>
fn bool App.drop_file(&self, Event event) {
	if (!self.dropped.allocator) self.dropped.init(self.allocator);
	if (event.kind == FILE_DROP) {
		self.dropped.push(event.text.copy(self.allocator));
		self.drop_x = event.x;
		self.drop_y = event.y;
		return false;
	}

	Element* root = self.root_tree();
	Element* target = root ? drop_target(hit_test(root, self.drop_x, self.drop_y), Paths::typeid) : null;
	bool queued = target && self.dropped.len();
	if (queued) {
		String[] paths = alloc::new_array(&self.message_arena, String, self.dropped.len());
		foreach (i, p : self.dropped) paths[i] = p.copy(&self.message_arena);
		Paths files = { paths };
		self.messages.push(target.on.drop.envelope(&self.message_arena, &files));
	}
	foreach (p : self.dropped) p.free(self.allocator);
	self.dropped.clear();
	return queued;
}
