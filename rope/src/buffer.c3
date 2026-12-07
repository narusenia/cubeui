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
 Where an edit changed a buffer's text, in the form a syntax tree such as tree-sitter's takes: the bytes from `start` to
 `old_end` became the bytes from `start` to `new_end`, with the line of each (from 0) and its column (bytes from the
 line's start).
*>
struct Change {
	sz start, old_end, new_end;
	sz start_line, old_end_line, new_end_line;
	sz start_column, old_end_column, new_end_column;
}

<* Told of every change to `buffer`'s text, by an edit, an undo or a redo, after it is made. *>
alias ChangeFn = fn void(void* data, Buffer* buffer, Change change);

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
	ChangeFn on_change; // null = none
	void* change_data; // passed to `on_change`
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
	change(self, from, to, text);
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
		change(self, e.at, e.at + e.inserted.len, e.removed);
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
		change(self, e.at, e.at + e.removed.len, e.inserted);
		self.done.push(e);
	} while (self.undone.len() && self.undone[^1].joined);
	self.open = false;
	return true;
}

// Replace the bytes from `from` to `to` with `text`, and tell `on_change`.
fn void change(Buffer* self, sz from, sz to, String text) @private {
	Rope* r = &self.text;
	Change c;
	if (self.on_change) {
		c = { .start = from, .old_end = to, .new_end = from + text.len };
		c.start_line = r.line_of(from);
		c.start_column = from - r.line_start(c.start_line);
		c.old_end_line = r.line_of(to);
		c.old_end_column = to - r.line_start(c.old_end_line);
	}
	r.remove(from, to);
	r.insert(from, text);
	if (!self.on_change) return;
	c.new_end_line = r.line_of(c.new_end);
	c.new_end_column = c.new_end - r.line_start(c.new_end_line);
	self.on_change(self.change_data, self, c);
}

fn void clear(Buffer* self, List{Edit}* edits) @private {
	foreach (e : *edits) {
		e.removed.free(self.text.allocator);
		e.inserted.free(self.text.allocator);
	}
	edits.clear();
}
