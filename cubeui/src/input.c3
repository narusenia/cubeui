module cubeui;
import cubeui::message, cubeui::entity, flex, std::math;

<* The topmost element at (x, y): the deepest one, and the last drawn among overlapping siblings. *>
fn Element* hit_test(Element* e, float x, float y) {
	if (!e.rect.contains(x, y)) return null;
	Element* hit = null;
	for (Element* c = e.first_child; c; c = c.next) {
		Element* child_hit = hit_test(c, x, y);
		if (child_hit) hit = child_hit; // later siblings are drawn on top
	}
	return hit ? hit : e;
}

<* Whether (x, y) is inside the rect; the right and bottom edges are outside. *>
fn bool flex::Rect.contains(&self, float x, float y) {
	return x >= self.x && y >= self.y && x < self.x + self.w && y < self.y + self.h;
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
	for (Element* e = root ? hit_test(root, x, y) : null; e; e = e.parent) {
		if (e.click) return NORMAL;
		if (e.style.drag) return DRAG;
	}
	return NORMAL;
}

fn WindowArea app_window_area(void* app, float x, float y) @private => ((App*)app).window_area(x, y);

fn Element* clickable(Element* e) @private {
	for (Element* p = e; p; p = p.parent) if (p.click) return p;
	return null;
}

<* Track hover and clicks; true when the window needs drawing again. *>
fn bool App.pointer(&self, Event event) {
	self.pointer_x = event.x;
	self.pointer_y = event.y;

	Element* root = self.root_tree();
	Element* hit = root ? hit_test(root, event.x, event.y) : null;
	bool changed = hit != self.hovered;
	self.hovered = hit;

	switch (event.kind) {
		case POINTER_DOWN:
			self.pressed = clickable(hit);
		case POINTER_UP:
			Element* target = clickable(hit);
			// the message lives in the element arena, which is only reset after messages are delivered
			if (target && target == self.pressed) self.messages.push(*target.click);
			self.pressed = null;
		default:
			break;
	}
	return changed;
}

<*
 Scroll the innermost scroll region under the pointer that can still move by the event's amount, clamped to its
 content, and render the entity that made the region again. True when one moved.
*>
fn bool App.scroll(&self, Event event) {
	Element* root = self.root_tree();
	if (!root) return false;

	for (Element* e = hit_test(root, event.x, event.y); e; e = e.parent) {
		Scroll* scroll = e.style.scroll;
		if (!scroll) continue;
		float x = math::clamp(scroll.x + event.dx, 0f, scroll.max_x);
		float y = math::clamp(scroll.y + event.dy, 0f, scroll.max_y);
		if (x == scroll.x && y == scroll.y) continue;
		scroll.x = x;
		scroll.y = y;
		self.entities.slots[e.entity].dirty = true; // its render may show the position
		return true;
	}
	return false;
}

<*
 Queue a KEY_DOWN or KEY_UP event for the `key` method of the focused entity, delivered with the other messages
 on the next frame. True when one was queued.
*>
fn bool App.key(&self, Event event) {
	// shortcut: the root view has the focus, until elements can hold it
	int index = self.root_entity();
	if (index < 0) return false;
	entity::Slot* slot = &self.entities.slots[index];
	if (!slot.key) return false;

	KeyEvent key = { .key = event.key, .mods = event.mods, .down = event.kind == KEY_DOWN, .repeat = event.repeat };
	self.messages.push(
		{
			.index = (uint)index,
			.generation = slot.generation,
			.type = slot.value.type,
			.deliver = slot.key,
			.msg = alloc::clone(&self.message_arena, key),
		}
	);
	return true;
}
