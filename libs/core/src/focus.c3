// Focus: the element that receives key events and text. Elements with `.focusable` take it when pressed or reached
// with Tab; the entity that rendered the focused element "has the focus".
module qbui;
import qbui::entity, std::collections::list;

<*
 Give the focus to the entity at slot `index` with `generation` (0: none): to its first focusable element in the
 window, or, when it shows none yet, to the first one it shows later. Both entities render again.
*>
fn void App.set_focus(&self, uint index, uint generation) {
	if (generation) {
		if (index >= self.entities.slots.len()) return;
		entity::Slot* slot = &self.entities.slots[index];
		if (!slot.live || slot.generation != generation) return; // a stale handle; its slot may hold another entity
	}
	Element* root = self.root_tree();
	Element* first = generation && root ? first_focusable_of(root, index) : null;
	if (first) {
		focus_element(self, first);
		return;
	}
	move_focus(self, root, index, generation, 0);
}

<*
 Give the focus to element `e` of the window's tree, sending `on_blur` to the element that had it and its ancestors,
 and `on_focus` to `e` and its ancestors.
*>
fn void focus_element(App* self, Element* e) @private {
	move_focus(self, self.root_tree(), e.entity, self.entities.slots[e.entity].generation, e.key());
}

// Move the focus to element `key` of entity `index` (key 0: the entity's first focusable one, found later).
fn void move_focus(App* self, Element* root, uint index, uint generation, ulong key) @private {
	Element* old = self.focused_element(root);
	if (index == self.window.focus_index && generation == self.window.focus_generation
		&& key == self.window.focus_key) return;
	int old_entity = self.focused_entity();
	if (old_entity >= 0) self.entities.slots[old_entity].dirty = true;
	for (Element* e = old; e; e = e.parent) if (e.on && e.on.blur) queue(self, *e.on.blur);

	self.window.focus_index = index;
	self.window.focus_generation = generation;
	self.window.focus_key = key;
	int fresh = self.focused_entity();
	if (fresh >= 0) self.entities.slots[fresh].dirty = true;
	Element* now = self.focused_element(root);
	for (Element* e = now; e; e = e.parent) if (e.on && e.on.focus) queue(self, *e.on.focus);
}

<* The slot index of the focused entity, or -1 when none has the focus or it was released. *>
fn int App.focused_entity(&self) {
	if (!self.window.focus_generation || self.window.focus_index >= self.entities.slots.len()) return -1;
	entity::Slot* slot = &self.entities.slots[self.window.focus_index];
	return slot.live && slot.generation == self.window.focus_generation ? (int)self.window.focus_index : -1;
}

<*
 The focused element in the tree under `root`, or null when nothing has the focus or the focused element is gone.
 When the focus was given to an entity, its first focusable element takes it here.
*>
fn Element* App.focused_element(&self, Element* root) {
	int index = self.focused_entity();
	if (index < 0 || !root) return null;
	if (self.window.focus_key) {
		Element* e = find_focusable(root, self.window.focus_key);
		if (e) return e;
	}
	// no key yet, or the focused element's key changed with its ancestors, as when a sibling panel was hidden: the
	// entity keeps the focus on its first focusable element
	Element* first = first_focusable_of(root, (uint)index);
	if (first) self.window.focus_key = first.key();
	return first;
}

<* Take the focus away; key events go to the window's root element again. *>
fn void App.blur(&self) => move_focus(self, self.root_tree(), 0, 0, 0);

<* Give the focus to the entity behind `handle`: to its first focusable element. *>
macro void Cx.focus(&self, handle) => self.app.set_focus(handle.index, handle.generation);

<* Take the focus away; key events go to the window's root element again. *>
fn void Cx.blur(&self) => self.app.blur();

<*
 Give the focus to the entity being rendered or updated, to its first focusable element, such as when a text field it
 opened closes.
*>
fn void Cx.focus_self(&self) => self.app.set_focus(self.entity, self.app.entities.slots[self.entity].generation);

<* Whether an element of the entity being rendered or updated has the focus in its window. *>
fn bool Cx.has_focus(&self) => self.app.has_focus_at(self.entity, self.app.entities.slots[self.entity].generation);

<*
 Whether an element of the entity at slot `index` with `generation` has the focus in any window: a render or a timer
 runs for the entity, not for the window it is shown in.
*>
fn bool App.has_focus_at(&self, uint index, uint generation) {
	Window* current = self.window;
	defer self.window = current;
	foreach (w : self.windows) {
		self.window = w;
		if (self.focused_entity() == (int)index && w.focus_generation == generation) return true;
	}
	return false;
}

<* Whether an element of the entity of `handle` has the focus in any window: `if (app.focused(self.search)) ...`. *>
macro bool App.focused(&self, handle) => self.has_focus_at(handle.index, handle.generation);

<* Whether an element of the entity of `handle` has the focus in any window: `if (cx.focused(self.search)) ...`. *>
macro bool Cx.focused(&self, handle) => self.app.has_focus_at(handle.index, handle.generation);

<* Give the focus to the entity of `handle`: to its first focusable element. *>
macro void App.focus(&self, handle) => self.set_focus(handle.index, handle.generation);

<* Give the focus to the nearest focusable element from `e` up, or take it away. *>
fn void focus_at(App* self, Element* e) @private {
	for (Element* p = e; p; p = p.parent) {
		if (!p.style.focusable) continue;
		focus_element(self, p);
		return;
	}
	self.blur();
}

<*
 Move the focus to the next focusable element in tree order (the previous one with `back`), wrapping around. False
 when the window has no focusable element.
*>
fn bool focus_next(App* self, bool back) @private {
	Element* root = self.root_tree();
	if (!root) return false;
	@pool() {
		List{Element*} order;
		order.tinit();
		// a popup that covers the window, such as a dialog, keeps the focus inside it
		Element* modal = top_cover(root);
		collect_focusable(modal ?: root, &order);
		sz n = order.len();
		if (!n) return false;
		Element* focused = self.focused_element(root);
		sz at = back ? 0 : n - 1; // without a focused one, Tab starts at the first and Shift+Tab at the last
		foreach (i, e : order) if (e == focused) at = i;
		focus_element(self, order[back ? (at + n - 1) % n : (at + 1) % n]);
		return true;
	};
}

<* Whether the window has a focusable element, so Tab moves the focus. *>
fn bool has_focusable(App* self) @private {
	Element* root = self.root_tree();
	return root && any_focusable(root);
}

fn bool any_focusable(Element* e) @private {
	if (e.style.focusable) return true;
	for (Element* c = e.first_child; c; c = c.next) if (any_focusable(c)) return true;
	return false;
}

// The focusable element with `key` under `e`.
fn Element* find_focusable(Element* e, ulong key) @private {
	if (e.style.focusable && e.key() == key) return e;
	for (Element* c = e.first_child; c; c = c.next) {
		Element* found = find_focusable(c, key);
		if (found) return found;
	}
	return null;
}

// The first focusable element of `entity` under `e`, depth first.
fn Element* first_focusable_of(Element* e, uint entity) @private {
	if (e.style.focusable && e.entity == entity) return e;
	for (Element* c = e.first_child; c; c = c.next) {
		Element* found = first_focusable_of(c, entity);
		if (found) return found;
	}
	return null;
}

fn void collect_focusable(Element* e, List{Element*}* out) @private {
	if (e.style.focusable) out.push(e);
	for (Element* c = e.first_child; c; c = c.next) collect_focusable(c, out);
}
