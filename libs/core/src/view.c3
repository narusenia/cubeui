// Nested views: each mount left by cx.view takes the place of its child view's root element.
module qbui;
import qbui::entity, qbui::logging;

<*
 Link every mount in the tree of each window to the current tree of its view, after renders. Each view's tree lives
 in its own arena and is replaced when the view renders again, so the links are made again every time.
*>
fn void link_views(App* self) @private {
	if (self.entities.released) {
		foreach (w : self.windows) {
			w.hovered = null; // it may point into a released view's tree
			w.redraw = true; // a window may show it, and no view there rendered to say so
		}
	}
	self.entities.released = false;
	self.link_pass++;
	foreach (&slot : self.entities.slots) if (slot.live && slot.tree) mark_mounts(self, slot.tree);

	Window* current = self.window;
	foreach (w : self.windows) {
		self.window = w;
		int root = self.root_entity();
		if (root < 0) continue;
		entity::Slot* slot = &self.entities.slots[root];
		slot.linked = self.link_pass;
		link(self, slot.tree);
	}
	self.window = current;
}

// Stamp the views that the mounts of one view's own tree place, without entering trees linked into it.
fn void mark_mounts(App* app, Element* e) @private {
	if (e.view_generation) {
		entity::Slot* slot = view_slot(app, e);
		if (slot) slot.mounted = app.link_pass;
		return;
	}
	for (Element* c = e.first_child; c; c = c.next) mark_mounts(app, c);
}

// The live slot with a tree that the mount `e` names, or null.
fn entity::Slot* view_slot(App* app, Element* e) @private {
	if (e.view_index >= app.entities.slots.len()) return null;
	entity::Slot* slot = &app.entities.slots[e.view_index];
	return slot.live && slot.generation == e.view_generation && slot.tree ? slot : null;
}

fn void link(App* app, Element* e) @private {
	if (e.view_generation) take_view(app, e);
	for (Element* c = e.first_child; c; c = c.next) {
		c.parent = e; // a view's tree may have been adopted by a mount that is gone or elsewhere now
		link(app, c);
	}
}

// Make the mount `e` a copy of its view's root element, adopting the root's children; empty when the view is gone,
// already placed this pass, or an ancestor of the mount.
fn void take_view(App* app, Element* e) @private {
	entity::Slot* slot = view_slot(app, e);
	if (slot && slot.linked == app.link_pass) {
		if (!app.warned_view_twice) {
			logging::warn("view %d is placed twice, or inside itself; only its first place shows it", e.view_index);
			app.warned_view_twice = true;
		}
		slot = null;
	}
	e.looked = false; // what a transition showed belongs to what the mount showed before
	if (!slot) {
		e.entity = e.parent ? e.parent.entity : 0; // not the gone view's, whose slot may hold a new entity
		e.rect = { };
		e.style = { };
		e.on = null;
		e.text = "";
		e.runs = { };
		e.image = { };
		e.external_texture = { };
		e.canvas = null;
		e.icon = null;
		e.shader = null;
		e.popup = null;
		e.first_child = null;
		e.last_child = null;
		return;
	}

	slot.linked = app.link_pass;
	Element* root = slot.tree;
	e.style = root.style;
	e.on = root.on;
	e.text = root.text;
	e.runs = root.runs;
	e.image = root.image;
	e.external_texture = root.external_texture;
	e.canvas = root.canvas;
	e.icon = root.icon;
	e.shader = root.shader;
	e.popup = root.popup;
	e.file = root.file;
	e.line = root.line;
	e.entity = root.entity;
	e.first_child = root.first_child;
	e.last_child = root.last_child;
	for (Element* c = e.first_child; c; c = c.next) c.parent = e;
}
