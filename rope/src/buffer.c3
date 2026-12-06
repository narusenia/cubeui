// A rope with undo and redo of grouped edits.
module rope;
import std::collections::list;

<* One replacement, kept to undo or redo it. *>
struct Edit @private {
	sz at;
	String removed;
	String inserted;
	bool joined; // undone and redone together with the edit before it
	ulong serial; // which edit this is, counted from 1 in its buffer
}

<*
 Text that is edited with `replace` and keeps its edits for `undo` and `redo`. Edits between two `checkpoint`
 calls form one group, which undo and redo take back or make again at once, as for one edit at several carets.
*>
struct Buffer {
	Rope text;
	List{Edit} done;
	List{Edit} undone;
	bool open; // an edit was made since the last checkpoint
	ulong edits; // edits made so far, to number them
	ulong saved; // the serial of the last edit done when `mark_saved` was called; 0 = none
}

<* A buffer holding a copy of `text`. *>
fn Buffer buffer(Allocator allocator, String text = "") {
	Buffer b = { .text = rope(allocator, text) };
	b.done.init(allocator);
	b.undone.init(allocator);
	return b;
}

<* Frees the text and the edits. *>
fn void Buffer.free(&self) {
	clear(self, &self.done);
	clear(self, &self.undone);
	self.done.free();
	self.undone.free();
	self.text.free();
}

<*
 Replaces the bytes from `from` up to, not including, `to` with `text`, and drops the edits that could be redone.
 @require from >= 0 && from <= to && to <= self.text.len()
*>
fn void Buffer.replace(&self, sz from, sz to, String text) {
	if (from == to && !text.len) return;

	Allocator a = self.text.allocator;
	Edit e = { from, self.text.copy(a, from, to), text.copy(a), self.open && self.done.len() > 0, ++self.edits };
	self.text.remove(from, to);
	self.text.insert(from, text);
	self.done.push(e);
	clear(self, &self.undone);
	self.open = true;
}

<* Remember the text as it is now as saved, such as when it was written to its file. *>
fn void Buffer.mark_saved(&self) => self.saved = last_serial(self);

<* Whether the text differs from where `mark_saved` was called, by edits undone or redone back to it or not. *>
fn bool Buffer.modified(&self) => last_serial(self) != self.saved;

fn ulong last_serial(Buffer* self) @private => self.done.len() ? self.done[^1].serial : 0;

<* Ends the current group: the next edit starts a new one. *>
fn void Buffer.checkpoint(&self) => self.open = false;

<* Takes back the last group of edits; false when there is none. *>
fn bool Buffer.undo(&self) {
	if (!self.done.len()) return false;

	while (true) {
		Edit e = self.done.pop()!!;
		self.text.remove(e.at, e.at + e.inserted.len);
		self.text.insert(e.at, e.removed);
		self.undone.push(e);
		if (!e.joined) break;
	}
	self.open = false;
	return true;
}

<* Makes the last undone group of edits again; false when there is none. *>
fn bool Buffer.redo(&self) {
	if (!self.undone.len()) return false;

	do {
		Edit e = self.undone.pop()!!;
		self.text.remove(e.at, e.at + e.removed.len);
		self.text.insert(e.at, e.inserted);
		self.done.push(e);
	} while (self.undone.len() && self.undone[^1].joined);
	self.open = false;
	return true;
}

fn void clear(Buffer* self, List{Edit}* edits) @private {
	foreach (e : *edits) {
		e.removed.free(self.text.allocator);
		e.inserted.free(self.text.allocator);
	}
	edits.clear();
}
