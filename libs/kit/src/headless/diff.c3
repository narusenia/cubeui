// The difference of two texts line by line, grouped into hunks that can each be accepted or rejected, with the
// changed part of a replaced line marked.
module qbui::kit::headless;
import std::math, std::collections::list;

<* Whether a line of a diff is in both texts, only the old one or only the new one. *>
enum DiffKind {
	SAME,
	REMOVED,
	ADDED,
}

<* One line of a diff. *>
struct DiffLine {
	DiffKind kind;
	sz old_line; // from 0, in the old text; SAME and REMOVED
	sz new_line; // from 0, in the new text; SAME and ADDED
	String text; // without the line break; a view of the diff's copy of its text
	sz mark_start, mark_end; // REMOVED and ADDED: the bytes that changed in a replaced line; equal = none marked
	sz hunk; // REMOVED and ADDED: the index of its hunk
}

<* What became of a hunk. *>
enum HunkState {
	PENDING,
	ACCEPTED, // its new lines are kept
	REJECTED, // its old lines are kept
}

<* A run of changed lines, between unchanged ones. *>
struct DiffHunk {
	sz first, end; // lines[first:end - first]
	HunkState state;
}

<* The diff of two texts: every line of both in order, and the hunks of changed lines. Free it with `free`. *>
struct TextDiff {
	Allocator allocator;
	String old_text, new_text; // copies, which the lines view
	bool new_newline; // the new text ends with a line break
	List{DiffLine} lines;
	List{DiffHunk} hunks;
}

// The lines of `text` without their breaks; a final break does not start another line.
fn String[] split_lines(String text) @private {
	List{String} lines;
	lines.tinit();
	sz from = 0;
	for (sz i = 0; i < text.len; i++) {
		if (text[i] != '\n') continue;
		lines.push(text[from:i - from].trim_right("\r"));
		from = i + 1;
	}
	if (from < text.len) lines.push(text[from..].trim_right("\r"));
	return lines.array_view();
}

<*
 The diff of `old` and `new`, by lines, with as few changed lines as can be (Myers's algorithm): each run of changed
 lines is a hunk, removed lines before added ones. The diff copies both texts.
*>
fn TextDiff diff_texts(String old, String new, Allocator allocator = mem) {
	TextDiff d = {
		.allocator = allocator,
		.old_text = old.copy(allocator),
		.new_text = new.copy(allocator),
		.new_newline = new.ends_with("\n")
	};
	d.lines.init(allocator);
	d.hunks.init(allocator);
	@pool() {
		String[] a = split_lines(d.old_text);
		String[] b = split_lines(d.new_text);
		sz prefix = 0;
		while (prefix < a.len && prefix < b.len && a[prefix] == b[prefix]) prefix++;
		sz suffix = 0;
		while (suffix < a.len - prefix && suffix < b.len - prefix && a[^suffix + 1] == b[^suffix + 1]) suffix++;

		for (sz i = 0; i < prefix; i++) d.lines.push({ SAME, i, i, b[i], 0, 0, 0 });
		middle(&d, a[prefix:a.len - prefix - suffix], b[prefix:b.len - prefix - suffix], prefix, prefix);
		for (sz i = suffix; i > 0; i--) d.lines.push({ SAME, a.len - i, b.len - i, b[^i], 0, 0, 0 });
	};
	group_hunks(&d);
	return d;
}

// The edits between `a` and `b`, which differ at both ends, appended to `d.lines`. `a0` and `b0` are their first lines'
// numbers. Keeps the furthest reach on each diagonal for every number of edits, and walks back through them.
fn void middle(TextDiff* d, String[] a, String[] b, sz a0, sz b0) @private {
	sz n = a.len;
	sz m = b.len;
	sz max = n + m;
	if (!max) return;
	sz[] v = mem::temp_array(sz, 2 * max + 3);
	List{sz[]} trace; // trace[e]: v[-e..e] after e edits
	trace.tinit();
	sz edits = 0;
	for (sz e = 0; e <= max; e++) {
		for (sz k = -e; k <= e; k += 2) {
			sz x;
			if (k == -e || (k != e && v[max + k - 1] < v[max + k + 1])) {
				x = v[max + k + 1]; // down: a line of b added
			} else {
				x = v[max + k - 1] + 1; // right: a line of a removed
			}
			sz y = x - k;
			while (x < n && y < m && a[x] == b[y]) {
				x++;
				y++;
			}
			v[max + k] = x;
		}
		sz[] row = mem::temp_array(sz, 2 * e + 1);
		row[..] = v[max - e:2 * e + 1];
		trace.push(row);
		if (v[max + n - m] >= n && (n - m) >= -e && (n - m) <= e) {
			edits = e;
			break;
		}
	}

	List{DiffLine} back; // the script from the end
	back.tinit();
	sz x = n;
	sz y = m;
	for (sz e = edits; e > 0; e--) {
		sz[] prev = trace[e - 1];
		sz k = x - y;
		sz pk = (k == -e || (k != e && prev[e - 1 + k - 1] < prev[e - 1 + k + 1])) ? k + 1 : k - 1;
		sz px = prev[e - 1 + pk];
		sz py = px - pk;
		while (x > px && y > py) {
			x--;
			y--;
			back.push({ SAME, a0 + x, b0 + y, b[y], 0, 0, 0 });
		}
		if (x == px) {
			back.push({ ADDED, 0, b0 + py, b[py], 0, 0, 0 });
		} else {
			back.push({ REMOVED, a0 + px, 0, a[px], 0, 0, 0 });
		}
		x = px;
		y = py;
	}
	while (x > 0 && y > 0) {
		x--;
		y--;
		back.push({ SAME, a0 + x, b0 + y, b[y], 0, 0, 0 });
	}
	for (sz i = back.len(); i > 0; i--) d.lines.push(back[i - 1]);
}

// Cut the changed lines into hunks, put each hunk's removed lines first, and mark what changed in the replaced lines.
fn void group_hunks(TextDiff* d) @private {
	sz i = 0;
	while (i < d.lines.len()) {
		if (d.lines[i].kind == SAME) {
			i++;
			continue;
		}
		sz first = i;
		while (i < d.lines.len() && d.lines[i].kind != SAME) i++;
		DiffLine[] run = d.lines.array_view()[first:i - first];
		@pool() {
			List{DiffLine} removed;
			removed.tinit();
			List{DiffLine} added;
			added.tinit();
			foreach (l : run) (l.kind == REMOVED ? &removed : &added).push(l);
			foreach (k, l : removed) run[k] = l;
			foreach (k, l : added) run[removed.len() + k] = l;
			sz pairs = math::min(removed.len(), added.len());
			for (sz k = 0; k < pairs; k++) mark_change(&run[k], &run[removed.len() + k]);
		};
		foreach (&l : run) l.hunk = d.hunks.len();
		d.hunks.push({ first, i, PENDING });
	}
}

// Mark the bytes of `old` and `new` between what they start and end with alike, when they have something alike.
fn void mark_change(DiffLine* old, DiffLine* new) @private {
	String a = old.text;
	String b = new.text;
	sz pre = 0;
	while (pre < a.len && pre < b.len && a[pre] == b[pre]) pre++;
	while (pre > 0 && pre < a.len && (a[pre] & 0xC0) == 0x80) pre--; // not inside a character
	sz post = 0;
	while (post < a.len - pre && post < b.len - pre && a[^post + 1] == b[^post + 1]) post++;
	while (post > 0 && (a[a.len - post] & 0xC0) == 0x80) post--;
	if (!pre && !post) return; // nothing alike: the whole line changed
	old.mark_start = pre;
	old.mark_end = a.len - post;
	new.mark_start = pre;
	new.mark_end = b.len - post;
}

<* Free the copies of the texts, the lines and the hunks. *>
fn void TextDiff.free(&self) {
	self.lines.free();
	self.hunks.free();
	self.old_text.free(self.allocator);
	self.new_text.free(self.allocator);
}

<*
 The text with each accepted hunk's new lines and every other hunk's old lines, ending with a line break when the new
 text does. Allocated with `allocator`.
*>
fn String TextDiff.merged(&self, Allocator allocator) {
	DString out;
	out.tinit();
	foreach (l : self.lines) {
		bool kept;
		switch (l.kind) {
			case SAME: kept = true;
			case REMOVED: kept = self.hunks[l.hunk].state != ACCEPTED;
			case ADDED: kept = self.hunks[l.hunk].state == ACCEPTED;
		}
		if (!kept) continue;
		out.append(l.text);
		out.append("\n");
	}
	if (!self.new_newline && out.len()) out.chop(out.len() - 1);
	return out.copy_str(allocator);
}
