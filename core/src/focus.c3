// Focus: the entity that receives key events. Elements with `.focusable` hand it to the entity that rendered them
// when pressed or reached with Tab.
module cubeui;
import cubeui::entity, std::collections::list;

<*
 Give the focus to the entity at slot `index` with `generation` (0: none); both it and the one that loses it render
 again.
*>
fn void App.set_focus(&self, uint index, uint generation) {
	if (index == self.focus_index && generation == self.focus_generation) return;
	int old = self.focused_entity();
	if (old >= 0) self.entities.slots[old].dirty = true;
	self.focus_index = index;
	self.focus_generation = generation;
	int fresh = self.focused_entity();
	if (fresh >= 0) self.entities.slots[fresh].dirty = true;
}

<* The slot index of the focused entity, or -1 when none has the focus or it was released. *>
fn int App.focused_entity(&self) {
	if (!self.focus_generation || self.focus_index >= self.entities.slots.len()) return -1;
	entity::Slot* slot = &self.entities.slots[self.focus_index];
	return slot.live && slot.generation == self.focus_generation ? (int)self.focus_index : -1;
}

<* Take the focus away; key events go to the window's root view again. *>
fn void App.blur(&self) => self.set_focus(0, 0);

<* Give the focus to the entity behind `handle`. *>
macro void Cx.focus(&self, handle) => self.app.set_focus(handle.index, handle.generation);

<* Take the focus away; key events go to the window's root view again. *>
fn void Cx.blur(&self) => self.app.blur();

<* Whether the entity being rendered or updated has the focus. *>
fn bool Cx.has_focus(&self) => self.app.focused_entity() == (int)self.entity;

<* Give the focus to the entity that rendered the nearest focusable element from `e` up, or take it away. *>
fn void App.focus_at(&self, Element* e) {
	for (Element* p = e; p; p = p.parent) {
		if (!p.style.focusable) continue;
		self.set_focus(p.entity, self.entities.slots[p.entity].generation);
		return;
	}
	self.blur();
}

<*
 Move the focus to the entity of the next focusable element in tree order (the previous one with `back`), wrapping
 around. False when the window has no focusable element.
*>
fn bool App.focus_next(&self, bool back) {
	Element* root = self.root_tree();
	if (!root) return false;
	@pool() {
		List{Element*} order;
		order.tinit();
		collect_focusable(root, &order);
		sz n = order.len();
		if (!n) return false;
		int focused = self.focused_entity();
		sz at = back ? 0 : n - 1; // without a focused one, Tab starts at the first and Shift+Tab at the last
		foreach (i, e : order) {
			if ((int)e.entity != focused) continue;
			at = i;
			if (back) break; // the first element of the focused entity, so Shift+Tab leaves it
		}
		for (sz step = 1; step <= n; step++) {
			Element* next = order[back ? (at + n - step) % n : (at + step) % n];
			if ((int)next.entity == focused) continue;
			self.set_focus(next.entity, self.entities.slots[next.entity].generation);
			return true;
		}
		return true; // only the focused entity is focusable
	};
}

<* Whether the window has a focusable element, so Tab moves the focus. *>
fn bool App.has_focusable(&self) {
	Element* root = self.root_tree();
	return root && find_focusable(root);
}

fn bool find_focusable(Element* e) @private {
	if (e.style.focusable) return true;
	for (Element* c = e.first_child; c; c = c.next) if (find_focusable(c)) return true;
	return false;
}

fn void collect_focusable(Element* e, List{Element*}* out) @private {
	if (e.style.focusable) out.push(e);
	for (Element* c = e.first_child; c; c = c.next) collect_focusable(c, out);
}
