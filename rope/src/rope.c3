// A text rope: chunks of bytes in a treap, with byte and line lookups in logarithmic time.
module rope;
import std::core::mem, std::math;

<* Bytes one chunk holds at most. *>
const sz CHUNK = 512;

struct Node @private {
	Node* left;
	Node* right;
	uint priority; // a heap on these keeps the tree balanced with high probability
	sz bytes; // in this subtree
	sz newlines; // in this subtree
	sz len; // bytes in data
	sz own_newlines; // newlines in data
	char[CHUNK] data;
}

<*
 Text as bytes, split into lines at '\n'. Make one with `rope`, free it with `free`. Offsets are bytes; the rope does
 not look at UTF-8, so callers keep offsets on character boundaries.
*>
struct Rope {
	Allocator allocator;
	Node* root;
	uint seed; // the state of the priority generator, fixed so that tests repeat
}

<* A rope holding a copy of `text`. *>
fn Rope rope(Allocator allocator, String text = "") {
	Rope r = { .allocator = allocator, .seed = 0x9e3779b9 };
	r.root = build(&r, text);
	return r;
}

<* Frees every chunk. *>
fn void Rope.free(&self) {
	free_tree(self, self.root);
	self.root = null;
}

<* Bytes in the rope. *>
fn sz Rope.len(&self) => self.root ? self.root.bytes : 0;

<* Lines in the rope: one more than the newlines, so an empty rope has one line. *>
fn sz Rope.line_count(&self) => (self.root ? self.root.newlines : 0) + 1;

<*
 Inserts `text` before the byte at `at`.
 @require at >= 0 && at <= self.len()
*>
fn void Rope.insert(&self, sz at, String text) {
	if (!text.len || insert_in_place(self.root, at, text)) return;

	Node* left;
	Node* right;
	split(self, self.root, at, &left, &right);
	self.root = merge(merge(left, build(self, text)), right);
}

<*
 Removes the bytes from `from` up to, not including, `to`.
 @require from >= 0 && from <= to && to <= self.len()
*>
fn void Rope.remove(&self, sz from, sz to) {
	if (from == to || remove_in_place(self.root, from, to)) return;

	Node* left;
	Node* rest;
	Node* middle;
	Node* right;
	split(self, self.root, from, &left, &rest);
	split(self, rest, to - from, &middle, &right);
	free_tree(self, middle);
	self.root = merge(left, right);
}

<*
 The byte at `at`.
 @require at >= 0 && at < self.len()
*>
fn char Rope.byte_at(&self, sz at) {
	Node* n = self.root;
	while (true) {
		sz left = bytes(n.left);
		if (at < left) {
			n = n.left;
		} else if (at < left + n.len) {
			return n.data[at - left];
		} else {
			at -= left + n.len;
			n = n.right;
		}
	}
}

<*
 The byte where line `line` starts, counted from 0.
 @require line >= 0 && line < self.line_count()
*>
fn sz Rope.line_start(&self, sz line) {
	if (line == 0) return 0;

	// the line starts after the line-th newline
	sz before = 0;
	Node* n = self.root;
	while (true) {
		sz left = newlines(n.left);
		if (line <= left) {
			n = n.left;
		} else if (line <= left + n.own_newlines) {
			sz k = line - left;
			for (sz i = 0; i < n.len; i++) {
				if (n.data[i] == '\n' && --k == 0) return before + bytes(n.left) + i + 1;
			}
			unreachable("own_newlines is out of step with the chunk");
		} else {
			line -= left + n.own_newlines;
			before += bytes(n.left) + n.len;
			n = n.right;
		}
	}
}

<*
 The line, counted from 0, that holds the byte at `at`; `len()` is on the last line.
 @require at >= 0 && at <= self.len()
*>
fn sz Rope.line_of(&self, sz at) {
	sz line = 0;
	Node* n = self.root;
	while (n) {
		sz left = bytes(n.left);
		if (at <= left) {
			n = n.left;
			continue;
		}
		line += newlines(n.left);
		sz end = at - left;
		if (end <= n.len) return line + count_newlines(n.data[:end]);
		line += n.own_newlines;
		at -= left + n.len;
		n = n.right;
	}
	return line;
}

<*
 A copy of the bytes from `from` up to, not including, `to`; free it with `allocator`.
 @require from >= 0 && from <= to && to <= self.len()
*>
fn String Rope.copy(&self, Allocator allocator, sz from, sz to) {
	char[] out = alloc::alloc_array(allocator, char, to - from);
	copy_range(self.root, from, to, out);
	return (String)out;
}

<* A copy of the whole text; free it with `allocator`. *>
fn String Rope.to_string(&self, Allocator allocator) => self.copy(allocator, 0, self.len());

<*
 A copy of line `line` without its newline; free it with `allocator`.
 @require line >= 0 && line < self.line_count()
*>
fn String Rope.line(&self, Allocator allocator, sz line) {
	sz start = self.line_start(line);
	sz end = line + 1 < self.line_count() ? self.line_start(line + 1) - 1 : self.len();
	return self.copy(allocator, start, end);
}

fn sz bytes(Node* n) @private => n ? n.bytes : 0;

fn sz newlines(Node* n) @private => n ? n.newlines : 0;

fn sz count_newlines(char[] s) @private {
	sz n = 0;
	foreach (c : s) {
		if (c == '\n') n++;
	}
	return n;
}

fn void update(Node* n) @private {
	n.bytes = bytes(n.left) + n.len + bytes(n.right);
	n.newlines = newlines(n.left) + n.own_newlines + newlines(n.right);
}

fn void set_data(Node* n, char[] s) @private {
	mem::move(&n.data, s.ptr, s.len); // s can be a part of n.data
	n.len = s.len;
	n.own_newlines = count_newlines(s);
}

fn Node* new_node(Rope* self, char[] s) @private {
	// xorshift32
	self.seed ^= self.seed << 13;
	self.seed ^= self.seed >> 17;
	self.seed ^= self.seed << 5;

	Node* n = alloc::new(self.allocator, Node);
	n.priority = self.seed;
	set_data(n, s);
	update(n);
	return n;
}

fn void free_tree(Rope* self, Node* n) @private {
	if (!n) return;
	free_tree(self, n.left);
	free_tree(self, n.right);
	alloc::free(self.allocator, n);
}

fn Node* build(Rope* self, String text) @private {
	Node* root = null;
	for (sz i = 0; i < text.len; i += CHUNK) {
		root = merge(root, new_node(self, text[i:math::min(CHUNK, text.len - i)]));
	}
	return root;
}

fn Node* merge(Node* a, Node* b) @private {
	if (!a) return b;
	if (!b) return a;
	if (a.priority > b.priority) {
		a.right = merge(a.right, b);
		update(a);
		return a;
	}
	b.left = merge(a, b.left);
	update(b);
	return b;
}

<* Splits `n` into the bytes before `at` and the rest, cutting a chunk in two when `at` falls inside it. *>
fn void split(Rope* self, Node* n, sz at, Node** left, Node** right) @private {
	if (!n) {
		*left = *right = null;
		return;
	}

	sz before = bytes(n.left);
	if (at <= before) {
		split(self, n.left, at, left, &n.left);
		update(n);
		*right = n;
	} else if (at >= before + n.len) {
		split(self, n.right, at - before - n.len, &n.right, right);
		update(n);
		*left = n;
	} else {
		sz k = at - before;
		Node* tail = new_node(self, n.data[k:n.len - k]);
		set_data(n, n.data[:k]);
		*right = merge(tail, n.right);
		n.right = null;
		update(n);
		*left = n;
	}
}

<* Inserts into the chunk that holds or ends at `at` when the text fits there; false when it does not. *>
fn bool insert_in_place(Node* n, sz at, String text) @private {
	if (!n) return false;

	sz before = bytes(n.left);
	bool inserted;
	if (n.left && at <= before) {
		inserted = insert_in_place(n.left, at, text);
	} else if (at > before + n.len) {
		inserted = insert_in_place(n.right, at - before - n.len, text);
	} else {
		if (n.len + text.len > CHUNK) return false;
		sz k = at - before;
		char* data = &n.data;
		mem::move(data + k + text.len, data + k, n.len - k);
		mem::copy(data + k, text.ptr, text.len);
		n.len += text.len;
		n.own_newlines += count_newlines(text);
		inserted = true;
	}
	if (inserted) update(n);
	return inserted;
}

<* Removes the bytes from one chunk when they all lie in it and leave some; false otherwise. *>
fn bool remove_in_place(Node* n, sz from, sz to) @private {
	if (!n) return false;

	sz before = bytes(n.left);
	bool removed;
	if (to <= before) {
		removed = remove_in_place(n.left, from, to);
	} else if (from >= before + n.len) {
		removed = remove_in_place(n.right, from - before - n.len, to - before - n.len);
	} else {
		if (from < before || to > before + n.len || to - from == n.len) return false;
		sz a = from - before;
		sz b = to - before;
		n.own_newlines -= count_newlines(n.data[a:b - a]);
		char* data = &n.data;
		mem::move(data + a, data + b, n.len - b);
		n.len -= b - a;
		removed = true;
	}
	if (removed) update(n);
	return removed;
}

<* Copies the bytes of `n` that lie between `from` and `to` into `out`, which starts at `from`. *>
fn void copy_range(Node* n, sz from, sz to, char[] out) @private {
	if (!n || from >= to) return;

	sz before = bytes(n.left);
	if (from < before) copy_range(n.left, from, math::min(to, before), out);
	sz a = math::max(from, before);
	sz b = math::min(to, before + n.len);
	if (a < b) mem::copy(out.ptr + a - from, (char*)&n.data + a - before, b - a);
	if (to > before + n.len) {
		sz skip = before + n.len;
		sz start = math::max(from, skip);
		copy_range(n.right, start - skip, to - skip, out[start - from..]);
	}
}

<* The longest path from the root to a chunk; lookups visit at most this many nodes. *>
fn sz Rope.depth(&self) => depth(self.root);

fn sz depth(Node* n) @private => n ? 1 + math::max(depth(n.left), depth(n.right)) : 0;
