// Views follow what they read: a render that reads an entity through its handle renders again when that entity is
// notified, with no subscription written by hand.
module qbui;
import qbui::entity, std::collections::list;

<*
 Mark dirty every live view whose last render read a dirty entity, and the views that read those in turn, so they
 render in this frame.
*>
fn void spread_changes(App* self) @private {
	entity::Slot[] slots = self.entities.slots.array_view();
	for (bool changed = true; changed;) {
		changed = false;
		foreach (&reader : slots) {
			if (!reader.live || reader.dirty || !reader.reads.len()) continue;
			foreach (key : reader.reads) {
				uint index = (uint)(key >> 32);
				if (index >= slots.len) continue;
				entity::Slot* read = &slots[index];
				if (!read.live || !read.dirty || read.generation != (uint)key) continue;
				reader.dirty = true;
				changed = true;
				break;
			}
		}
	}
}
