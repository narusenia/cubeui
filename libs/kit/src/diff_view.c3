// Two texts shown as a diff, in one column or side by side, with a choice to accept or reject each hunk.
module qbui::kit;
import qbui, std::math, std::collections::list;

alias TextDiff = headless::TextDiff;
alias DiffLine = headless::DiffLine;
alias DiffHunk = headless::DiffHunk;
alias HunkState = headless::HunkState;

<*
 A diff view: an entity that shows `diff`, with Accept and Reject on each hunk until it is decided. Unchanged runs
 longer than twice `context` lines fold to a line that opens them. Make one with `diff_view`, and learn of decisions
 with `on_decide`.
*>
struct DiffView {
	TextDiff diff;
	bool side_by_side; // the old text at the left and the new at the right, instead of one column
	int context; // unchanged lines kept around each hunk when the rest fold
	FontId font; // the code's; 0 = the element's
	List{sz} opened; // the first lines of the folds opened
	sz decided; // the hunk last accepted or rejected, for `on_decide`
	Kept on_decided;
}

<* A view of the diff of `old` and `new`; the view copies both. *>
fn DiffView diff_view(String old, String new, bool side_by_side = false, int context = 3, FontId font = 0) {
	DiffView v = {
		.diff = headless::diff_texts(old, new),
		.side_by_side = side_by_side,
		.context = context,
		.font = font
	};
	v.opened.init(mem);
	return v;
}

<*
 Send the message, or run the method, given as `cx.on_click` takes them, when a hunk is accepted or rejected; read
 `decided` and its state in the handler.
*>
macro void Handle{DiffView}.on_decide(self, Cx* cx, ...) => cx.keep(&self.peek(cx).on_decided, cx.handler(...$vaarg));

<* Free the diff. *>
fn void DiffView.free(&self) {
	self.diff.free();
	self.opened.free();
	self.on_decided.free();
}

fn void decide_hunk(DiffView* self, Cx* cx, sz hunk, HunkState state) @private {
	self.diff.hunks[hunk].state = state;
	self.decided = hunk;
	cx.send(self.on_decided);
}

<* Keep the new lines of hunk `hunk`, as its Accept button does. *>
fn void DiffView.accept(&self, Cx* cx, sz hunk) => decide_hunk(self, cx, hunk, ACCEPTED);

<* Keep the old lines of hunk `hunk`, as its Reject button does. *>
fn void DiffView.reject(&self, Cx* cx, sz hunk) => decide_hunk(self, cx, hunk, REJECTED);

<* Show the unchanged lines folded from line `first` on, as a click on the fold does. *>
fn void DiffView.open_fold(&self, Cx* cx, sz first) => self.opened.push(first);

// How wide a line number is, for the widest number of the diff.
fn float number_width(Theme* t, DiffView* self) @private {
	sz most = 1;
	if (self.diff.lines.len()) {
		DiffLine last = self.diff.lines[^1];
		most = math::max(last.old_line, last.new_line) + 1;
	}
	int digits = 1;
	for (; most >= 10; most /= 10) digits++;
	return digits * t.font_size.sm * 0.65f + t.space * 3;
}

fn Color line_color(Theme* t, DiffLine* l, bool marked) @private {
	switch (l.kind) {
		case ADDED: return t.success.alpha(marked ? 90 : 36);
		case REMOVED: return t.danger.alpha(marked ? 90 : 36);
		default: return { };
	}
}

// One side of a line: its number and its text, with the changed part marked. Null draws an empty side.
fn void line_side(Cx* cx, DiffView* self, DiffLine* l, bool old, float numbers, Style box) @private {
	Theme* t = cx.theme();
	if (l) box.bg = line_color(t, l, false);
	cx.@div(box) {
		if (!l) return;
		sz number = old ? l.old_line : l.new_line;
		Style digits = { .w = numbers, .flex = ROW, .justify = END, .pr = t.space * 2 };
		cx.@div(digits) {
			cx.textf("%d", number + 1, style: { .color = t.muted, .font_size = t.font_size.sm, .nowrap = true });
		};
		String sign = l.kind == ADDED ? "+" : l.kind == REMOVED ? "-" : " ";
		cx.text(sign, { .w = t.space * 3, .color = t.muted, .font = self.font, .nowrap = true });
		TextRun[1] mark = { { .start = l.mark_start, .end = l.mark_end, .background = line_color(t, l, true) } };
		Style text = { .color = t.text, .font = self.font, .nowrap = true, .grow = 1 };
		cx.styled_text(l.text, l.mark_end > l.mark_start ? mark[..] : { }, text);
	};
}

fn void unified_line(Cx* cx, DiffView* self, DiffLine* l, float numbers) @private {
	Theme* t = cx.theme();
	Style row = { .flex = ROW, .align = CENTER, .bg = line_color(t, l, false) };
	cx.@div(row) {
		Style digits = { .w = numbers, .flex = ROW, .justify = END, .pr = t.space * 2 };
		Style number = { .color = t.muted, .font_size = t.font_size.sm, .nowrap = true };
		cx.@div(digits) {
			if (l.kind != ADDED) cx.textf("%d", l.old_line + 1, style: number);
		};
		cx.@div(digits) {
			if (l.kind != REMOVED) cx.textf("%d", l.new_line + 1, style: number);
		};
		String sign = l.kind == ADDED ? "+" : l.kind == REMOVED ? "-" : " ";
		cx.text(sign, { .w = t.space * 3, .color = t.muted, .font = self.font, .nowrap = true });
		TextRun[1] mark = { { .start = l.mark_start, .end = l.mark_end, .background = line_color(t, l, true) } };
		Style text = { .color = t.text, .font = self.font, .nowrap = true, .grow = 1 };
		cx.styled_text(l.text, l.mark_end > l.mark_start ? mark[..] : { }, text);
	};
}

// A hunk's header: how many lines it changes, and its buttons or what became of it.
fn void hunk_header(Cx* cx, DiffView* self, sz index) @private {
	Theme* t = cx.theme();
	DiffHunk* h = &self.diff.hunks[index];
	sz removed = 0;
	for (sz i = h.first; i < h.end; i++) {
		if (self.diff.lines[i].kind == REMOVED) removed++;
	}
	Style bar = { .flex = ROW, .align = CENTER, .gap = t.space * 2, .px = t.space * 3, .py = t.space, .bg = t.surface };
	cx.@div(bar) {
		Style note = { .color = t.muted, .font_size = t.font_size.sm, .grow = 1, .nowrap = true };
		cx.textf("-%d +%d", removed, h.end - h.first - removed, style: note);
		switch (h.state) {
			case PENDING:
				button(cx, "Reject", cx.on_click(&DiffView.reject, index), icon: qbui::icon(Lucide.X));
				button(
					cx,
					"Accept",
					cx.on_click(&DiffView.accept, index),
					kind: PRIMARY,
					icon: qbui::icon(Lucide.CHECK)
				);
			case ACCEPTED:
				cx.text("Accepted", { .color = t.success, .font_size = t.font_size.sm });
			case REJECTED:
				cx.text("Rejected", { .color = t.danger, .font_size = t.font_size.sm });
		}
	};
}

// The lines of hunk `index`: removed then added in one column, or side by side in pairs.
fn void hunk_lines(Cx* cx, DiffView* self, sz index, float numbers) @private {
	DiffHunk* h = &self.diff.hunks[index];
	if (!self.side_by_side) {
		for (sz i = h.first; i < h.end; i++) unified_line(cx, self, &self.diff.lines[i], numbers);
		return;
	}
	sz removed = h.first;
	while (removed < h.end && self.diff.lines[removed].kind == REMOVED) removed++;
	sz left = removed - h.first;
	sz right = h.end - removed;
	for (sz k = 0; k < math::max(left, right); k++) {
		DiffLine* old = k < left ? &self.diff.lines[h.first + k] : null;
		DiffLine* new = k < right ? &self.diff.lines[removed + k] : null;
		pair_row(cx, self, old, new, numbers);
	}
}

fn void pair_row(Cx* cx, DiffView* self, DiffLine* old, DiffLine* new, float numbers) @private {
	Theme* t = cx.theme();
	cx.@div({ .flex = ROW }) {
		Style half = { .flex = ROW, .align = CENTER, .grow = 1, .w = 1, .clip = true };
		line_side(cx, self, old, true, numbers, half);
		cx.box({ .w = 1, .bg = t.border });
		line_side(cx, self, new, false, numbers, half);
	};
}

fn void same_line(Cx* cx, DiffView* self, DiffLine* l, float numbers) @private {
	if (self.side_by_side) {
		pair_row(cx, self, l, l, numbers);
	} else {
		unified_line(cx, self, l, numbers);
	}
}

// The unchanged lines `first` to `end`: those near a hunk, and a fold for the rest unless it was opened.
fn void same_run(Cx* cx, DiffView* self, sz first, sz end, float numbers) @private {
	Theme* t = cx.theme();
	sz keep_before = first > 0 ? self.context : 0; // after the hunk above
	sz keep_after = end < self.diff.lines.len() ? self.context : 0; // before the hunk below
	sz hidden = end - first > keep_before + keep_after ? end - first - keep_before - keep_after : 0;
	bool opened = false;
	foreach (o : self.opened) opened = opened || o == first;
	if (hidden < 2 || opened) {
		for (sz i = first; i < end; i++) same_line(cx, self, &self.diff.lines[i], numbers);
		return;
	}
	for (sz i = first; i < first + keep_before; i++) same_line(cx, self, &self.diff.lines[i], numbers);
	Style fold = {
		.flex = ROW,
		.align = CENTER,
		.gap = t.space * 2,
		.px = t.space * 3,
		.py = t.space,
		.bg = t.surface,
		.hover = { .bg = t.hover },
	};
	cx.@div(fold, cx.on_click(&DiffView.open_fold, first)) {
		cx.icon(Lucide.CHEVRON_DOWN, { .w = 14, .color = t.muted });
		cx.textf("%d unchanged lines", hidden, style: { .color = t.muted, .font_size = t.font_size.sm });
	};
	for (sz i = end - keep_after; i < end; i++) same_line(cx, self, &self.diff.lines[i], numbers);
}

<* Draws the diff in a bordered box: each hunk under a header with its buttons, unchanged runs folded. *>
fn void DiffView.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	float numbers = number_width(t, self);
	Style box = { .flex = COLUMN, .border = 1, .border_color = t.border, .rounded = t.radius.md, .clip = true };
	cx.@div(box) {
		sz i = 0;
		sz count = self.diff.lines.len();
		while (i < count) {
			DiffLine* l = &self.diff.lines[i];
			if (l.kind == SAME) {
				sz end = i;
				while (end < count && self.diff.lines[end].kind == SAME) end++;
				same_run(cx, self, i, end, numbers);
				i = end;
				continue;
			}
			hunk_header(cx, self, l.hunk);
			hunk_lines(cx, self, l.hunk, numbers);
			i = self.diff.hunks[l.hunk].end;
		}
	};
}
