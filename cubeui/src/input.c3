module cubeui;
import cubeui::message, flex;

<* The topmost element at (x, y): the deepest one, and the last drawn among overlapping siblings. *>
fn Element* hit_test(Element* e, float x, float y) {
	if (!e.rect.contains(x, y)) return null;
	Element* hit = null;
	for (Element* c = e.first_child; c; c = c.next) {
		Element* h = hit_test(c, x, y);
		if (h) hit = h; // later siblings are drawn on top
	}
	return hit ? hit : e;
}

fn bool flex::Rect.contains(
	&self,
	float x,
	float y
) => x >= self.x && y >= self.y && x < self.x + self.w && y < self.y + self.h;

<* Whether `e` is `other` or one of its ancestors. *>
fn bool Element.contains(&self, Element* other) {
	for (Element* p = other; p; p = p.parent) if (p == self) return true;
	return false;
}

<* DRAG where the topmost element at (x, y), or one of its ancestors, has `.drag`; NORMAL elsewhere. *>
fn WindowArea App.window_area(&self, float x, float y) {
	Element* root = self.root_tree();
	for (Element* e = root ? hit_test(root, x, y) : null; e; e = e.parent) if (e.style.drag) return DRAG;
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
