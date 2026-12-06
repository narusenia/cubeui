// A multi-line text editor for code: a rope buffer, several carets and selections, undo, line numbers.
module qbui::kit;
import qbui, qbui::entity, qbui::keymap, rope, std::math, std::collections::list;

<* What a key press does in an editor; its keymap binds chords to these. *>
enum EditorAction {
	LEFT,
	RIGHT,
	UP,
	DOWN,
	HOME,
	END,
	SELECT_LEFT,
	SELECT_RIGHT,
	SELECT_UP,
	SELECT_DOWN,
	SELECT_HOME,
	SELECT_END,
	SELECT_ALL,
	ADD_CARET_ABOVE,
	ADD_CARET_BELOW,
	SINGLE_CARET,
	NEWLINE,
	TAB,
	BACKSPACE,
	DELETE,
	COPY,
	CUT,
	PASTE,
	UNDO,
	REDO,
}

<* One caret and the selection it ends: bytes between `anchor` and `caret`, either way round. *>
struct Selection {
	sz anchor;
	sz caret;
}

<* Messages an editor sends itself. *>
enum EditorMsg {
	BLINK,
}

<*
 A multi-line editor for code. Make one with `editor`, create it as an entity and place it with `cx.view(handle)`; its
 text is `buffer.text`. Every edit applies at each caret, and undo takes back what one key did at all of them. Lines
 do not wrap.
*>
struct Editor {
	Allocator allocator;
	rope::Buffer buffer;
	List{Selection} selections; // sorted, apart from each other; the last one added is `primary`
	sz primary;
	List{Selection[]} undo_carets; // the selections before each group of edits in the buffer's history
	List{Selection[]} redo_carets;
	keymap::Keymap{EditorAction} keymap;
	FontId font; // a monospace font from `app.add_font`, or 0
	float font_size; // 0 = the theme's
	sz tab_width; // spaces Tab inserts
	Scroll scroll;
	bool typing; // the last edit was typed text, which the next typed text joins in one undo step
	TimerId blink;
	bool caret_hidden;
	float row_height; // of the last render, in logical pixels, for the pointer
	float text_left; // where the text starts in a row, after the line numbers
}

<* An editor holding `text` with one caret at its start; its memory comes from `allocator`. *>
fn Editor editor(Allocator allocator, String text = "", FontId font = 0, float font_size = 0) {
	Editor e = { .allocator = allocator, .font = font, .font_size = font_size, .tab_width = 4 };
	e.buffer = rope::buffer(allocator, text);
	e.selections.init(allocator);
	e.selections.push({ 0, 0 });
	e.undo_carets.init(allocator);
	e.redo_carets.init(allocator);
	e.keymap.init(allocator);
	foreach (binding : DEFAULT_EDITOR_KEYS) e.keymap.bind(binding.chord, binding.action)!!;
	return e;
}

struct EditorKey @private {
	String chord;
	EditorAction action;
}

const EditorKey[*] DEFAULT_EDITOR_KEYS @private = {
	{ "left", LEFT },
	{ "right", RIGHT },
	{ "up", UP },
	{ "down", DOWN },
	{ "home", HOME },
	{ "end", END },
	{ "cmd+left", HOME },
	{ "cmd+right", END },
	{ "shift+left", SELECT_LEFT },
	{ "shift+right", SELECT_RIGHT },
	{ "shift+up", SELECT_UP },
	{ "shift+down", SELECT_DOWN },
	{ "shift+home", SELECT_HOME },
	{ "shift+end", SELECT_END },
	{ "cmd+shift+left", SELECT_HOME },
	{ "cmd+shift+right", SELECT_END },
	{ "primary+a", SELECT_ALL },
	{ "cmd+alt+up", ADD_CARET_ABOVE }, // macOS
	{ "cmd+alt+down", ADD_CARET_BELOW },
	{ "ctrl+alt+up", ADD_CARET_ABOVE }, // Linux and Windows
	{ "ctrl+alt+down", ADD_CARET_BELOW },
	{ "escape", SINGLE_CARET },
	{ "enter", NEWLINE },
	{ "tab", TAB },
	{ "backspace", BACKSPACE },
	{ "delete", DELETE },
	{ "primary+c", COPY },
	{ "primary+x", CUT },
	{ "primary+v", PASTE },
	{ "primary+z", UNDO },
	{ "primary+shift+z", REDO },
	{ "ctrl+y", REDO },
};

<* Free the buffer, the selections, the undo history and the keymap. *>
fn void Editor.free(&self) {
	self.buffer.free();
	self.selections.free();
	clear_carets(self, &self.undo_carets);
	clear_carets(self, &self.redo_carets);
	self.undo_carets.free();
	self.redo_carets.free();
	self.keymap.free();
}

<* A copy of the whole text; free it with `allocator`. *>
fn String Editor.text(&self, Allocator allocator) => self.buffer.text.to_string(allocator);

<* The editor's `on_key_down`: runs the action its keymap binds the key to; other keys go on up the tree. *>
fn void Editor.press_key(&self, Cx* cx, KeyEvent event) {
	EditorAction? action = self.keymap.lookup(event);
	if (catch action) {
		cx.propagate();
		cx.skip_render();
		return;
	}
	if (action != UNDO && action != REDO) self.typing = false;
	self.act(cx, action);
	self.caret_hidden = false;
	reveal_primary(self, cx);
}

<* The editor's `on_text`: inserts typed text at every caret. *>
fn void Editor.type_text(&self, Cx* cx, TextEvent event) {
	// shortcut: an input method's composition is not shown until it is committed, until the editor needs it
	if (event.composing) return cx.skip_render();
	if (!self.typing) self.begin_edit();
	self.typing = true;
	self.insert(event.text);
	self.caret_hidden = false;
	reveal_primary(self, cx);
}

fn void Editor.update(&self, Cx* cx, EditorMsg msg) {
	self.caret_hidden = !self.caret_hidden;
}

<* Do `action` at every caret. *>
fn void Editor.act(&self, Cx* cx, EditorAction action) {
	switch (action) {
		case LEFT: self.move_carets(LEFT, false);
		case RIGHT: self.move_carets(RIGHT, false);
		case UP: self.move_carets(UP, false);
		case DOWN: self.move_carets(DOWN, false);
		case HOME: self.move_carets(HOME, false);
		case END: self.move_carets(END, false);
		case SELECT_LEFT: self.move_carets(LEFT, true);
		case SELECT_RIGHT: self.move_carets(RIGHT, true);
		case SELECT_UP: self.move_carets(UP, true);
		case SELECT_DOWN: self.move_carets(DOWN, true);
		case SELECT_HOME: self.move_carets(HOME, true);
		case SELECT_END: self.move_carets(END, true);
		case SELECT_ALL: self.set_caret(self.buffer.text.len(), 0);
		case ADD_CARET_ABOVE: self.add_caret_by_line(-1);
		case ADD_CARET_BELOW: self.add_caret_by_line(1);
		case SINGLE_CARET: self.set_caret(self.selections[self.primary].caret);
		case NEWLINE: self.edit("\n");
		case TAB:
			@pool() {
				DString spaces;
				spaces.init(tmem);
				spaces.append_char_repeat(' ', self.tab_width);
				self.edit(spaces.str_view());
			};
		case BACKSPACE: self.delete(LEFT);
		case DELETE: self.delete(RIGHT);
		case COPY: copy_selections(self, cx);
		case CUT:
			copy_selections(self, cx);
			self.edit("");
		case PASTE:
			@pool() {
				self.edit(cx.paste(tmem));
			};
		case UNDO: step_history(self, true);
		case REDO: step_history(self, false);
	}
}

<* One caret at `caret`, selecting from `anchor` (-1: nothing). *>
fn void Editor.set_caret(&self, sz caret, sz anchor = -1) {
	self.selections.clear();
	self.selections.push({ anchor < 0 ? caret : anchor, caret });
	self.primary = 0;
}

<* Adds a caret at `at`, merged with a selection it falls in. *>
fn void Editor.add_caret(&self, sz at) {
	self.selections.push({ at, at });
	self.primary = self.selections.len() - 1;
	normalize(self);
}

<* Starts a group of edits that one undo takes back. *>
fn void Editor.begin_edit(&self) {
	self.buffer.checkpoint();
	Selection[] before = alloc::clone_slice(self.allocator, self.selections.array_view());
	self.undo_carets.push(before);
	clear_carets(self, &self.redo_carets);
}

<* Puts `text` in place of every selection, as one undo step. *>
fn void Editor.edit(&self, String text) {
	sz before = self.buffer.done.len();
	self.begin_edit();
	self.insert(text);
	if (self.buffer.done.len() == before) alloc::free(self.allocator, self.undo_carets.pop()!!.ptr); // nothing changed
}

<* Puts `text` in place of every selection, in the current undo step. *>
fn void Editor.insert(&self, String text) {
	sz shift = 0;
	foreach (&s : self.selections) {
		sz from = math::min(s.anchor, s.caret) + shift;
		sz to = math::max(s.anchor, s.caret) + shift;
		self.buffer.replace(from, to, text);
		s.anchor = s.caret = from + text.len;
		shift += text.len - (to - from);
	}
	normalize(self);
}

<* Deletes every selection, or where nothing is selected the character on the `side` of the caret. *>
fn void Editor.delete(&self, EditorAction side) {
	foreach (&s : self.selections) {
		if (s.anchor == s.caret) s.anchor = side == LEFT ? char_before(self, s.caret) : char_after(self, s.caret);
	}
	self.edit("");
}

<*
 Moves every caret by `how` (LEFT, RIGHT, UP, DOWN, HOME, END); with `select` the anchors stay, else a selection
 collapses to its side.
*>
fn void Editor.move_carets(&self, EditorAction how, bool select) {
	foreach (&s : self.selections) {
		sz from = math::min(s.anchor, s.caret);
		sz to = math::max(s.anchor, s.caret);
		sz at;
		switch (how) {
			case LEFT: at = !select && from != to ? from : char_before(self, s.caret);
			case RIGHT: at = !select && from != to ? to : char_after(self, s.caret);
			case UP: at = by_lines(self, s.caret, -1);
			case DOWN: at = by_lines(self, s.caret, 1);
			case HOME: at = self.buffer.text.line_start(self.buffer.text.line_of(s.caret));
			case END: at = line_end(self, self.buffer.text.line_of(s.caret));
			default: unreachable("not a move");
		}
		s.caret = at;
		if (!select) s.anchor = at;
	}
	normalize(self);
}

fn void Editor.add_caret_by_line(&self, int lines) {
	Selection p = self.selections[self.primary];
	sz line = self.buffer.text.line_of(p.caret) + lines;
	if (line < 0 || line >= self.buffer.text.line_count()) return;
	self.add_caret(by_lines(self, p.caret, lines));
}

// The end of line `line`, before its '\n'.
fn sz line_end(Editor* self, sz line) @private {
	rope::Rope* r = &self.buffer.text;
	return line + 1 < r.line_count() ? r.line_start(line + 1) - 1 : r.len();
}

fn sz char_before(Editor* self, sz at) @private {
	if (at == 0) return 0;
	at--;
	while (at > 0 && (self.buffer.text.byte_at(at) & 0xC0) == 0x80) at--;
	return at;
}

fn sz char_after(Editor* self, sz at) @private {
	sz len = self.buffer.text.len();
	if (at >= len) return len;
	at++;
	while (at < len && (self.buffer.text.byte_at(at) & 0xC0) == 0x80) at++;
	return at;
}

<*
 The place `lines` lines up or down from `at`, as many characters into its line as `at` is into its own, or the line's
 end; the first or last line's start or end when there is no such line.
*>
fn sz by_lines(Editor* self, sz at, sz lines) @private {
	// shortcut: the column counts characters, which keeps it in monospace text without wide characters
	rope::Rope* r = &self.buffer.text;
	sz line = r.line_of(at);
	sz target = line + lines;
	if (target < 0) return 0;
	if (target >= r.line_count()) return r.len();
	sz column = 0;
	for (sz i = r.line_start(line); i < at; i = char_after(self, i)) column++;
	sz end = line_end(self, target);
	sz to = r.line_start(target);
	for (sz i = 0; i < column && to < end; i++) to = char_after(self, to);
	return to;
}

// Sorts the selections and merges those that touch or overlap, keeping `primary` on the one it was in.
fn void normalize(Editor* self) @private {
	Selection p = self.selections[self.primary];
	sz n = self.selections.len();
	for (sz i = 1; i < n; i++) {
		// insertion sort by start: the list is short and nearly sorted
		for (sz j = i; j > 0 && low(self.selections[j]) < low(self.selections[j - 1]); j--) {
			Selection t = self.selections[j];
			self.selections[j] = self.selections[j - 1];
			self.selections[j - 1] = t;
		}
	}
	sz kept = 0;
	for (sz i = 0; i < n; i++) {
		Selection s = self.selections[i];
		if (kept > 0 && low(s) <= high(self.selections[kept - 1])) {
			Selection* last = &self.selections[kept - 1];
			sz from = math::min(low(*last), low(s));
			sz to = math::max(high(*last), high(s));
			bool forward = last.caret >= last.anchor;
			*last = forward ? { from, to } : { to, from };
			continue;
		}
		self.selections[kept++] = s;
	}
	while (self.selections.len() > kept) (void)self.selections.pop();
	self.primary = 0;
	foreach (i, s : self.selections) if (low(s) <= p.caret && p.caret <= high(s)) self.primary = i;
}

fn sz low(Selection s) @private => math::min(s.anchor, s.caret);

fn sz high(Selection s) @private => math::max(s.anchor, s.caret);

fn void copy_selections(Editor* self, Cx* cx) @private {
	@pool() {
		DString out;
		out.init(tmem);
		foreach (i, s : self.selections) {
			if (low(s) == high(s)) continue;
			if (out.len()) out.append_char('\n');
			out.append(self.buffer.text.copy(tmem, low(s), high(s)));
		}
		if (out.len()) cx.copy(out.str_view());
	};
}

// Undo (`back`) or redo one group of edits, and put the carets back where they were around it.
fn void step_history(Editor* self, bool back) @private {
	List{Selection[]}* from = back ? &self.undo_carets : &self.redo_carets;
	List{Selection[]}* to = back ? &self.redo_carets : &self.undo_carets;
	if (!(back ? self.buffer.undo() : self.buffer.redo())) return;

	Selection[] now = alloc::clone_slice(self.allocator, self.selections.array_view());
	Selection[]? kept = from.pop();
	to.push(now);
	if (try kept) {
		self.selections.clear();
		foreach (s : kept) self.selections.push(s);
		alloc::free(self.allocator, kept.ptr);
		self.primary = self.selections.len() - 1;
	}
	self.typing = false;
}

fn void clear_carets(Editor* self, List{Selection[]}* list) @private {
	foreach (s : *list) alloc::free(self.allocator, s.ptr);
	list.clear();
}

const float GUTTER_GAP @private = 12;

// How text in the editor is set, for measuring it as it is drawn.
fn Style text_style(Editor* self, Cx* cx) @private {
	return { .font = self.font, .font_size = self.font_size ?: cx.theme().font_size, .nowrap = true };
}

// The x of byte `at` of line `line`, from the start of the text.
fn float x_of(Editor* self, Cx* cx, sz line, sz at) @private {
	@pool() {
		sz start = self.buffer.text.line_start(line);
		String s = self.buffer.text.copy(tmem, start, line_end(self, line));
		return cx.app.layout_text(s, float::inf, text_style(self, cx)).position_of(at - start).x;
	};
}

// Scrolls so the primary caret shows.
fn void reveal_primary(Editor* self, Cx* cx) @private {
	if (!self.row_height) return; // not rendered yet
	sz caret = self.selections[self.primary].caret;
	sz line = self.buffer.text.line_of(caret);
	self.scroll.reveal(self.text_left + x_of(self, cx, line, caret), line * self.row_height, 2, self.row_height);
}

<* The editor's `on_pointer_down`: a press places the caret, with Shift extends the selection, with Alt adds a caret. *>
fn void Editor.press(&self, Cx* cx, PointerEvent event) {
	if (event.button != qbui::LEFT_BUTTON || !self.row_height) return cx.skip_render();
	rope::Rope* r = &self.buffer.text;
	sz line = (sz)math::clamp(
		math::floor((event.y + self.scroll.y) / self.row_height),
		0f,
		(float)(r.line_count() - 1)
	);
	sz at;
	@pool() {
		sz start = r.line_start(line);
		String s = r.copy(tmem, start, line_end(self, line));
		TextLayout layout = cx.app.layout_text(s, float::inf, text_style(self, cx));
		at = start + layout.offset_at(event.x + self.scroll.x - self.text_left, 0);
	};
	switch {
		case event.mods.alt: self.add_caret(at);
		case event.mods.shift:
			self.selections[self.primary].caret = at;
			normalize(self);
		default: self.set_caret(at);
	}
	self.typing = false;
	self.caret_hidden = false;
}

fn void Editor.render(&self, Cx* cx) {
	Theme* theme = cx.theme();
	bool focused = cx.has_focus();
	entity::Handle{Editor} me = entity::current(cx);
	if (focused && !(ulong)self.blink) self.blink = me.send_every(cx, CARET_BLINK, EditorMsg.BLINK);
	if (!focused && (ulong)self.blink) {
		cx.cancel_timer(self.blink);
		self.blink = (TimerId)0;
		self.caret_hidden = false;
	}

	rope::Rope* r = &self.buffer.text;
	Style text = text_style(self, cx);
	@pool() {
		TextLayout digits = cx.app.layout_text(string::tformat("%d", r.line_count()), float::inf, text);
		self.row_height = digits.line_spacing;
		float gutter = digits.lines[0].width;
		self.text_left = gutter + GUTTER_GAP;
		Color highlight = theme.primary;
		highlight.a = focused ? 64 : 32;
		Color caret_color = focused && !self.caret_hidden ? theme.text : { 0, 0, 0, 0 };

		cx.@uniform_list(
			&self.scroll,
			r.line_count(),
			self.row_height,
			{
				.grow = 1,
				.bg = theme.surface,
				.font = self.font,
				.font_size = text.font_size,
				.focusable = true,
				.cursor = TEXT
			},
			cx.on_key_down(&Editor.press_key),
			cx.on_text(&Editor.type_text),
			cx.on_pointer_down(&Editor.press) ; sz row
		) {
			sz start = r.line_start(row);
			sz end = line_end(self, row);
			String line = r.copy(tmem, start, end);
			TextLayout layout = cx.app.layout_text(line, float::inf, text);
			cx.@div({ .flex = ROW, .h = self.row_height }) {
				cx.text(string::tformat("%d", row + 1), { .w = gutter, .color = theme.muted, .nowrap = true });
				cx.box({ .w = GUTTER_GAP });
				foreach (i, s : self.selections) {
					if (high(s) < start || low(s) > end) continue;
					if (low(s) != high(s)) {
						float x = layout.position_of(math::max(low(s), start) - start).x;
						// a selection that goes on past the line shows its line break as a space's width
						float right = high(s) > end ? layout.position_of(line.len).x + text.font_size / 2
							: layout.position_of(high(s) - start).x;
						Style box = { .w = right - x, .h = self.row_height, .bg = highlight, .overlay = true };
						box.mx = x;
						cx.box(box);
					}
					if (s.caret >= start && s.caret <= end) {
						Style bar = { .w = 2, .h = self.row_height, .bg = caret_color, .overlay = true };
						bar.text_caret = i == self.primary; // input method candidates go to the primary caret
						bar.mx = layout.position_of(s.caret - start).x;
						cx.box(bar);
					}
				}
				cx.text(line, { .nowrap = true });
			};
		};
	};
}
