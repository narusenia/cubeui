// Views follow what they read: a render that reads an entity through its handle renders again when that entity is
// notified, with no subscription written by hand.
module cubeui;
import cubeui::entity, std::collections::list;

<* Record that the render of the entity at `reader` read the entity at `index` with `generation`. *>
fn void App.note_read(&self, uint reader, uint index, uint generation) {
	if (reader == index) return;
	entity::Slot* slot = &self.entities.slots[reader];
	ulong key = (ulong)index << 32 | generation;
	if (!slot.reads.is_initialized()) slot.reads.init(self.entities.allocator, 4);
	if (!slot.reads.contains(key)) slot.reads.push(key);
}

<*
 Mark dirty every live view whose last render read a dirty entity, and the views that read those in turn, so they
 render in this frame.
*>
fn void App.spread_changes(&self) {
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
