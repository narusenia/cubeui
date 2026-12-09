// Views follow what they read: a render that reads an entity through its handle renders again when that entity is
// notified, with no subscription written by hand.
module qbui;
import qbui::entity, std::collections::list, std::io;

<*
 Mark dirty every live view whose last render read a dirty entity, and the views that read those in turn, so they
 render in this frame.
*>
fn void spread_changes(App* self) @private {
	for (bool changed = true; changed;) {
		changed = false;
		for (uint i = 0; i < self.entities.slots.len(); i++) {
			entity::Slot* reader = &self.entities.slots[i];
			if (!reader.live || reader.dirty || reader.pending || !reader.reads.len() || !read_changed(
				self,
				reader
			)) continue;
			if (!reader.compute) {
				reader.dirty = true;
				changed = true;
			} else if (reader.effect) {
				reader.pending = true; // run after the changes are spread
			} else if (reader.computed >= MAX_COMPUTES) {
				log_cycle(reader);
			} else if (run_compute(self, i)) {
				self.entities.slots[i].dirty = true; // a memo whose value changed renders its readers
				changed = true;
			}
		}
	}
	// signals, memos and effects have reached their readers; an effect that ran sees only what changes after it
	foreach (&slot : self.entities.slots) if (!slot.render) slot.dirty = false;
}

// Whether an entity that `reader` read in its last render or computation is dirty.
fn bool read_changed(App* self, entity::Slot* reader) @private {
	foreach (key : reader.reads) {
		uint index = (uint)(key >> 32);
		if (index >= self.entities.slots.len()) continue;
		entity::Slot* read = &self.entities.slots[index];
		if (read.live && read.dirty && read.generation == (uint)key) return true;
	}
	return false;
}

// A memo computed this often in one frame is in a cycle with another.
const ushort MAX_COMPUTES = 16;

fn void log_cycle(entity::Slot* memo) @private {
	if (memo.computed++ == MAX_COMPUTES) io::eprintn(
		"qbui: memos read each other in a cycle; this one keeps its last value"
	);
}

<*
 Run the effects whose reads changed, once each in a frame, and spread what they change. An effect asked to run again
 in the same frame waits for the next one.
*>
fn void run_effects(App* self) @private {
	for (bool ran = true; ran;) {
		ran = false;
		for (uint i = 0; i < self.entities.slots.len(); i++) {
			entity::Slot* slot = &self.entities.slots[i];
			if (!slot.live || !slot.pending || slot.computed) continue;
			slot.pending = false;
			run_compute(self, i);
			ran = true;
		}
		if (ran) spread_changes(self);
	}
}

// Start a frame's count of computations again.
fn void reset_computes(App* self) @private {
	foreach (&slot : self.entities.slots) slot.computed = 0;
}
