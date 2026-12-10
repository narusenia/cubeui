// A multi-line text editor for code: a rope buffer, several carets and selections, undo, line numbers.
module qbui::kit;
import qbui, qbui::keymap, rope, std::math, std::time, std::collections::list, std::sort;

<*
 Colors line `row` (from 0) of an editor's text: append to `runs` the runs of `line` (offsets in the line, sorted and
 apart), in the temp allocator, such as syntax colors from `theme`. `data` is the editor's `hook_data`, such as a
 syntax tree of the whole text that the buffer's `on_change` keeps up to date. `editor` is the editor being drawn,
 to read its carets and selections, such as to mark the bracket that matches the caret's; do not change it here.
 `line` is the text's own, without an input method's composition; the editor moves the runs around it.
*>
alias Highlighter = fn void(void* data, Editor* editor, Theme* theme, sz row, String line, List{TextRun}* runs);

<*
 Draws the marks of line `row` (from 0), such as a diagnostic's icon and its tooltip, with `cx` inside a column
 `marker_width` wide and a row tall, left of the line number. `data` is the editor's `hook_data`. Handlers made with
 `cx` belong to the editor.
*>
alias GutterMarker = fn void(void* data, Cx* cx, sz row);

<* One caret and the selection it ends: bytes between `anchor` and `caret`, either way round. *>
struct Selection {
	sz anchor;
	sz caret;
}

<* Messages an editor sends itself. *>
enum EditorMsg {
	BLINK,
	DRAG_SCROLL, // a drag rests past the edge: scroll on
	HOVER, // the pointer rested on the text for HOVER_DELAY
}

<* Which spaces and tabs an editor marks: spaces with a faint dot, tabs with a faint line across their width. *>
enum WhitespaceMarks {
	NONE,
	SELECTION, // only inside a selection
	BOUNDARY, // all but single spaces between words: tabs, leading and trailing whitespace, runs of two or more
	ALL,
}

<* How long the pointer rests on an editor's text before it asks the app what to show there. *>
const Duration HOVER_DELAY = qbui::ms(500);

const Duration DRAG_SCROLL_EVERY @private = qbui::ms(16);

<*
 A multi-line editor for code. Make one with `editor`, create it as an entity and place it with `cx.view(handle)`; its
 text is `buffer.text`. Every edit applies at each caret, and undo takes back what one key did at all of them. Lines
 wrap at its width unless `wrap` is false.
*>
struct Editor {
	Allocator allocator;
	rope::Buffer buffer;
	List{Selection} selections; // sorted, apart from each other; the last one added is `primary`
	sz primary;
	List{Selection[]} undo_carets; // the selections before each group of edits in the buffer's history
	List{Selection[]} redo_carets;
	keymap::Keymap{TextAction} keymap;
	FontId font; // a monospace font from `app.add_font`, or 0
	float font_size; // 0 = the theme's
	sz tab_width; // spaces Tab inserts, unless `hard_tabs`
	bool hard_tabs; // Tab inserts a tab character; how wide it shows is the font's tab stop (`app.set_tab_stop`)
	WhitespaceMarks show_whitespace; // which spaces and tabs show as faint dots and lines; NONE by default
	bool show_indent_guides; // draw a faint line where each indent level of a line starts; off by default
	bool auto_indent; // Enter indents the new line as the caret's, one level more after `{`, `(` or `[`; on by default
	bool match_brackets; // outline the bracket beside the primary caret and its pair; off by default
	Scroll scroll;
	bool revealing; // scroll the primary caret into view once a layout has sized the editor; see `reveal_caret`
	bool typing; // the last edit was typed text, which the next typed text joins in one undo step
	TimerId blink;
	bool caret_hidden;
	bool dragging; // a press is selecting as the pointer moves
	uint drag_clicks; // 1 extends the drag by characters, 2 by words, 3 by lines, from `drag_origin`
	sz[2] drag_origin; // the word or line the press selected
	PointerEvent drag_event; // the last move of the drag, for scrolling on while the pointer rests past the edge
	TimerId drag_timer; // 0 while the drag is inside the editor
	bool wrap; // lines wrap at the editor's width; on by default
	bool hide_line_numbers; // no gutter of line numbers, as in a prompt or a note
	float row_height; // of one line of text in the last render, in logical pixels
	float text_left; // where the text starts in a row, after the box's border and padding and the line numbers
	float text_top; // the box's border and padding above the first row
	float wrap_width; // the width the rows were measured at
	RowHeights rows; // of each line, wrapped; measured as lines come into view
	Highlighter highlight; // colors the lines; null = plain text
	GutterMarker marker; // draws marks beside line numbers; null = none
	// the app's state for its hooks, passed to `highlight`, `marker` and the buffer's `on_change`, such as a syntax tree
	void* hook_data;
	float marker_width; // the width of the marks' column, in logical pixels
	TextLook look; // its box and colors in place of the theme's
	TextLookOf look_of; // when set, makes `look` from the theme on each render
	bool complete_words; // open the completion list while a word is typed, not only on COMPLETE; with `app_completes`, ask
	bool app_completes; // COMPLETE asks the app (`on_completion_asked`) instead of listing words
	String complete_after; // with `app_completes`, typed characters that ask too, such as "." and ":"
	Kept completion_asked; // sent when the app is asked for completions; it answers with `show_completions`
	bool completing; // the completion list is open
	TextLook completion_look; // the completion list's box (`own_box`), word color and chosen word's background
	TextLookOf completion_look_of; // when set, makes `completion_look` from the theme on each render
	List{Completion} matches; // its items, owned
	sz completion_from; // where the text the chosen item replaces starts, up to the primary caret
	Scroll completion_scroll; // the completion list's scroll position
	bool completion_revealing; // scroll the chosen item into view on the next render
	float completion_width; // the widest item of the list, measured once it renders; 0 = not yet
	Kept hover_asked; // sent when the pointer rests on the text for HOVER_DELAY; `hover_at` is the byte under it
	sz hover_at; // the byte the pointer rested on; -1 = none
	String hover_text; // shown in a popup at `hover_at`, set with `show_hover`; owned
	TextRun[] hover_runs; // how parts of `hover_text` are painted; owned
	sz hover_pending; // the byte under the pointer now, waiting for HOVER_DELAY; -1 = none
	TimerId hover_timer;
	sz chosen; // the word Enter or Tab puts in
	DString composition; // an input method's text not yet committed, shown at the primary caret
	sz[2] composition_target; // the part of it the input method converts now, as byte offsets in it
	ulong revision; // counts the changes to the text
	Kept changed; // sent when the user changes the text; see `on_change`
}

<*
 Send the message, or run the method, given as `cx.on_click` takes them, when the user changes the text. Call it in the
 render
 that places the editor: `self.editor.on_change(cx, &Main.edited);`. Text set from code sends nothing.
*>
macro void Handle{Editor}.on_change(self, Cx* cx, ...) => cx.keep(&self.peek(cx).changed, cx.handler(...$vaarg));

<* An editor holding `text` with one caret at its start; its memory comes from `allocator`. *>
fn Editor editor(String text = "", FontId font = 0, float font_size = 0, Allocator allocator = mem) {
	Editor e = {
		.allocator = allocator,
		.font = font,
		.font_size = font_size,
		.tab_width = 4,
		.wrap = true,
		.auto_indent = true
	};
	e.rows.init(allocator);
	e.buffer = rope::buffer(allocator, text);
	e.selections.init(allocator);
	e.selections.push({ 0, 0 });
	e.undo_carets.init(allocator);
	e.redo_carets.init(allocator);
	e.keymap.init(allocator);
	e.matches.init(allocator);
	e.hover_at = e.hover_pending = -1;
	e.composition.init(allocator);
	bind_editor_keys(&e.keymap);
	return e;
}

<*
 Bind the editor's default keys in `keys`, after its other bindings: an app that rebuilds an editor's keymap from
 the user's settings calls `keys.clear()`, this, then binds the user's chords over them.
*>
fn void bind_editor_keys(keymap::Keymap{TextAction}* keys) {
	foreach (binding : DEFAULT_EDITOR_KEYS) keys.bind(binding.chord, binding.action)!!;
}

struct EditorKey @private {
	String chord;
	TextAction action;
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
	{ "alt+left", WORD_LEFT }, // macOS
	{ "alt+right", WORD_RIGHT },
	{ "alt+shift+left", SELECT_WORD_LEFT },
	{ "alt+shift+right", SELECT_WORD_RIGHT },
	{ "alt+backspace", DELETE_WORD_LEFT },
	{ "alt+delete", DELETE_WORD_RIGHT },
	{ "ctrl+left", WORD_LEFT }, // Linux and Windows
	{ "ctrl+right", WORD_RIGHT },
	{ "ctrl+shift+left", SELECT_WORD_LEFT },
	{ "ctrl+shift+right", SELECT_WORD_RIGHT },
	{ "ctrl+backspace", DELETE_WORD_LEFT },
	{ "ctrl+delete", DELETE_WORD_RIGHT },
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
	{ "ctrl+space", COMPLETE },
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
	self.rows.free();
	close_completion(self);
	self.matches.free();
	self.composition.free();
	self.changed.free();
	self.completion_asked.free();
	self.hover_asked.free();
	close_hover(self);
}

// The buffer tells its `on_change` with the editor's `hook_data`, as the other hooks get it.
fn void hand_hook_data(Editor* self) @private {
	self.buffer.change_data = self.hook_data;
}

<* Put `text` in place of everything, with no undo history, the caret at the start and the text saved. *>
fn void Editor.set_text(&self, String text) {
	rope::ChangeFn on_change = self.buffer.on_change;
	sz old_len = self.buffer.text.len();
	sz old_lines = self.buffer.text.line_count();
	sz old_column = old_len - self.buffer.text.line_start(old_lines - 1);
	self.buffer.free();
	self.buffer = rope::buffer(self.allocator, text);
	self.buffer.on_change = on_change;
	self.buffer.change_data = self.hook_data;
	if (on_change) on_change(
		self.hook_data,
		&self.buffer,
		whole_change(&self.buffer.text, old_len, old_lines - 1, old_column)
	);
	clear_carets(self, &self.undo_carets);
	clear_carets(self, &self.redo_carets);
	self.selections.clear();
	self.selections.push({ 0, 0 });
	self.primary = 0;
	self.typing = false;
	self.dragging = false; // its origin was in the old text; a running drag scroll stops at its next step
	close_completion(self);
	self.composition.clear();
	self.rows.reset(0, self.row_height); // every line is measured again
	self.scroll.x = 0;
	self.scroll.y = 0;
}

<* Whether the text differs from when it was last marked saved, or set. *>
fn bool Editor.modified(&self) => self.buffer.modified();

<* Remember the text as it is now as saved, such as when it was written to its file. *>
fn void Editor.mark_saved(&self) => self.buffer.mark_saved();

<* A copy of the whole text; free it with `allocator`. *>
fn String Editor.text(&self, Allocator allocator) => self.buffer.text.to_string(allocator);

<*
 The editor's `on_key_down`: runs the action its keymap binds the key to; other keys go on up the tree, and so does
 SINGLE_CARET (Escape) when there is one caret, no selection and no popup.
*>
fn void Editor.press_key(&self, Cx* cx, KeyEvent event) {
	if (self.composition.len()) return cx.skip_render(); // the input method has the keys
	if (self.completing && completion_key(self, cx, event)) return;
	TextAction? action = self.keymap.lookup(event);
	if (catch action) {
		cx.propagate();
		cx.skip_render();
		return;
	}
	if (action == SINGLE_CARET && has_nothing_to_collapse(self)) {
		cx.propagate(); // such as Escape for the app's find bar
		cx.skip_render();
		return;
	}
	self.act(cx, action);
}

// One caret, nothing selected and no popup: SINGLE_CARET would change nothing.
fn bool has_nothing_to_collapse(Editor* self) @private {
	if (self.selections.len() != 1 || self.hover_text.len) return false;
	Selection s = self.selections[0];
	return s.anchor == s.caret;
}

<* The editor's `on_text`: inserts typed text at every caret, or shows an input method's composition. *>
fn void Editor.type_text(&self, Cx* cx, TextEvent event) {
	bool composed = self.composition.len() > 0;
	self.composition.clear();
	if (event.composing) {
		self.composition.append(event.text);
		self.composition_target = { 0, 0 };
		sz start = event.selection_start;
		sz end = start + (sz)event.selection_length;
		if (start >= 0 && end <= event.text.len) self.composition_target = { start, end };
		self.caret_hidden = false;
		return reveal_primary(self, cx);
	}
	if (!event.text.len) {
		if (!composed) cx.skip_render(); // else the composition goes away
		return;
	}
	close_hover(self);
	if (!self.typing) self.begin_edit();
	self.typing = true;
	ulong before = self.revision;
	self.insert(event.text);
	if (self.revision != before) cx.send(self.changed);
	if (self.app_completes) {
		char last = event.text[^1];
		bool trigger = self.complete_after.contains(event.text[^1:1]) || (self.complete_words && is_word_byte(last));
		if (self.completing || trigger) cx.send(self.completion_asked);
	} else if (self.completing || self.complete_words) {
		self.complete();
	}
	self.caret_hidden = false;
	reveal_primary(self, cx);
}

fn void Editor.update(&self, Cx* cx, EditorMsg msg) {
	switch (msg) {
		case BLINK:
			self.caret_hidden = !self.caret_hidden;
			cx.repaint(); // the views that read the editor show the same
		case DRAG_SCROLL: self.drag(cx, self.drag_event);
		case HOVER:
			self.hover_timer = (TimerId)0;
			self.hover_at = self.hover_pending;
			cx.send(self.hover_asked);
			cx.skip_render();
	}
}

<* Do `action` at every caret. *>
fn void Editor.act(&self, Cx* cx, TextAction action) {
	ulong before = self.revision;
	if (action != UNDO && action != REDO) self.typing = false;
	if (action != COMPLETE) close_completion(self);
	close_hover(self);
	defer {
		if (self.revision != before) cx.send(self.changed);
		self.caret_hidden = false;
		reveal_primary(self, cx);
	}
	switch (action) {
		case LEFT: self.move_carets(cx, LEFT, false);
		case RIGHT: self.move_carets(cx, RIGHT, false);
		case UP: self.move_carets(cx, UP, false);
		case DOWN: self.move_carets(cx, DOWN, false);
		case HOME: self.move_carets(cx, HOME, false);
		case END: self.move_carets(cx, END, false);
		case SELECT_LEFT: self.move_carets(cx, LEFT, true);
		case SELECT_RIGHT: self.move_carets(cx, RIGHT, true);
		case SELECT_UP: self.move_carets(cx, UP, true);
		case SELECT_DOWN: self.move_carets(cx, DOWN, true);
		case SELECT_HOME: self.move_carets(cx, HOME, true);
		case SELECT_END: self.move_carets(cx, END, true);
		case WORD_LEFT: self.move_carets(cx, WORD_LEFT, false);
		case WORD_RIGHT: self.move_carets(cx, WORD_RIGHT, false);
		case SELECT_WORD_LEFT: self.move_carets(cx, WORD_LEFT, true);
		case SELECT_WORD_RIGHT: self.move_carets(cx, WORD_RIGHT, true);
		case DELETE_WORD_LEFT: self.delete(WORD_LEFT);
		case DELETE_WORD_RIGHT: self.delete(WORD_RIGHT);
		case SELECT_ALL: self.set_caret(self.buffer.text.len(), 0);
		case ADD_CARET_ABOVE: self.add_caret_by_line(cx, -1);
		case ADD_CARET_BELOW: self.add_caret_by_line(cx, 1);
		case SINGLE_CARET: self.set_caret(self.selections[self.primary].caret);
		case NEWLINE: newline(self);
		case TAB:
			if (self.hard_tabs) {
				self.edit("\t");
			} else {
				@pool() {
					DString spaces;
					spaces.init(tmem);
					spaces.append_char_repeat(' ', self.tab_width);
					self.edit(spaces.str_view());
				};
			}
		case BACKSPACE: self.delete(LEFT);
		case DELETE: self.delete(RIGHT);
		case COPY: copy_selections(self, cx);
		case CUT:
			copy_selections(self, cx);
			self.edit("");
		case PASTE:
			@pool() {
				paste(self, cx.paste(tmem));
			};
		case UNDO: step_history(self, true);
		case REDO: step_history(self, false);
		case COMPLETE:
			if (self.app_completes) {
				cx.send(self.completion_asked);
			} else {
				self.complete();
			}
	}
}

<* One caret at `caret`, selecting from `anchor` (-1: nothing). *>
fn void Editor.set_caret(&self, sz caret, sz anchor = -1) {
	self.selections.clear();
	self.selections.push({ anchor < 0 ? caret : anchor, caret });
	self.primary = 0;
}

<* The primary selection: the one the last caret added ends, or the only one. *>
fn Selection Editor.selection(&self) => self.selections[self.primary];

<* The byte offset of the primary caret. *>
fn sz Editor.caret(&self) => self.selections[self.primary].caret;

<*
 One caret at `caret`, selecting from `anchor` (both byte offsets, kept within the text), and with `reveal` scrolled
 into view on the next render, as `reveal_caret` does. Render the editor again to show it, as `handle.edit(cx)` does.
*>
fn void Editor.select(&self, sz anchor, sz caret, bool reveal = true) {
	sz len = self.buffer.text.len();
	self.set_caret(math::clamp(caret, (sz)0, len), math::clamp(anchor, (sz)0, len));
	self.caret_hidden = false;
	if (reveal) self.reveal_caret();
}

<*
 Scroll the primary caret into view on the next render, or, while the editor was never laid out, on the first render
 after a layout sized it: a caret set before the editor is shown, or far from the lines measured so far, still lands
 in view. Render the editor again to do it.
*>
fn void Editor.reveal_caret(&self) => self.revealing = true;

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
}

// A letter, a digit or any character past ASCII, such as kana and kanji: what words are made of, as in a text field.
fn bool is_word_byte(char c) @private => c >= 0x80 || c.is_alnum() || c == '_';

// Forgets the carets of undone edits once the buffer has, after an edit that changed the text.
fn void forget_redo(Editor* self) @private {
	if (!self.buffer.undone.len()) clear_carets(self, &self.redo_carets);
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
		if (from == to && !text.len) {
			s.anchor = s.caret = from; // moved by the deletions before it
			continue;
		}
		hand_hook_data(self);
		self.buffer.replace(from, to, text);
		self.revision++;
		s.anchor = s.caret = from + text.len;
		shift += text.len - (to - from);
	}
	forget_redo(self);
	normalize(self);
}

<*
 Deletes every selection, or where nothing is selected the character (LEFT, RIGHT) or the word (WORD_LEFT,
 WORD_RIGHT) on that side of the caret.
*>
fn void Editor.delete(&self, TextAction side) {
	sz before = self.buffer.done.len();
	self.begin_edit(); // before the carets grow into what they delete, so undo puts them back as they were
	foreach (&s : self.selections) {
		if (s.anchor != s.caret) continue;
		switch (side) {
			case LEFT: s.anchor = char_before(self, s.caret);
			case RIGHT: s.anchor = char_after(self, s.caret);
			case WORD_LEFT: s.anchor = word_before(self, s.caret);
			case WORD_RIGHT: s.anchor = word_after(self, s.caret);
			default: unreachable("not a side");
		}
	}
	normalize(self); // carets whose words overlap delete them once
	self.insert("");
	if (self.buffer.done.len() == before) alloc::free(self.allocator, self.undo_carets.pop()!!.ptr); // nothing changed
}

// Paste `text` at every caret, one line at each when it has as many lines as there are carets.
fn void paste(Editor* self, String text) @private {
	if (self.selections.len() < 2) return self.edit(text);
	@pool() {
		String[] lines = text.trim_right("\n").tsplit("\n");
		if (lines.len != self.selections.len()) return self.edit(text);
		self.begin_edit();
		replace_each(self, lines);
	};
}

// Puts `texts[i]` in place of selection `i`, in the current undo step.
fn void replace_each(Editor* self, String[] texts) @private {
	sz shift = 0;
	foreach (i, &s : self.selections) {
		sz from = math::min(s.anchor, s.caret) + shift;
		sz to = math::max(s.anchor, s.caret) + shift;
		hand_hook_data(self);
		self.buffer.replace(from, to, texts[i]);
		self.revision++;
		s.anchor = s.caret = from + texts[i].len;
		shift += texts[i].len - (to - from);
	}
	forget_redo(self);
	normalize(self);
}

// Enter at every caret, as one undo step; with `auto_indent` each new line starts as indented as the caret's line.
fn void newline(Editor* self) @private {
	if (!self.auto_indent) return self.edit("\n");
	@pool() {
		String[] texts = mem::temp_array(String, self.selections.len());
		foreach (i, s : self.selections) texts[i] = indented_newline(self, low(s));
		self.begin_edit();
		replace_each(self, texts);
	};
}

// A line break before byte `at` and the leading whitespace of its line, one level more after an opening bracket.
fn String indented_newline(Editor* self, sz at) @private {
	rope::Rope* r = &self.buffer.text;
	sz start = r.line_start(r.line_of(at));
	sz indent = start;
	while (indent < at && is_blank(r.byte_at(indent))) indent++;
	sz last = at;
	while (last > indent && is_blank(r.byte_at(last - 1))) last--;
	char before = last > start ? r.byte_at(last - 1) : 0;
	DString out;
	out.init(tmem);
	out.append_char('\n');
	out.append(r.copy(tmem, start, indent));
	if (before == '{' || before == '(' || before == '[') {
		if (self.hard_tabs) {
			out.append_char('\t');
		} else {
			out.append_char_repeat(' ', self.tab_width);
		}
	}
	return out.str_view();
}

<*
 Moves every caret by `how` (LEFT, RIGHT, UP, DOWN, HOME, END); with `select` the anchors stay, else a selection
 collapses to its side.
*>
fn void Editor.move_carets(&self, Cx* cx, TextAction how, bool select) {
	foreach (&s : self.selections) {
		sz from = math::min(s.anchor, s.caret);
		sz to = math::max(s.anchor, s.caret);
		sz at;
		switch (how) {
			case LEFT: at = !select && from != to ? from : char_before(self, s.caret);
			case RIGHT: at = !select && from != to ? to : char_after(self, s.caret);
			case UP: at = by_rows(self, cx, s.caret, -1);
			case DOWN: at = by_rows(self, cx, s.caret, 1);
			case WORD_LEFT: at = word_before(self, s.caret);
			case WORD_RIGHT: at = word_after(self, s.caret);
			case HOME: at = self.buffer.text.line_start(self.buffer.text.line_of(s.caret));
			case END: at = line_end(self, self.buffer.text.line_of(s.caret));
			default: unreachable("not a move");
		}
		s.caret = at;
		if (!select) s.anchor = at;
	}
	normalize(self);
}

fn void Editor.add_caret_by_line(&self, Cx* cx, int lines) {
	Selection p = self.selections[self.primary];
	sz line = self.buffer.text.line_of(p.caret) + lines;
	if (line < 0 || line >= self.buffer.text.line_count()) return;
	self.add_caret(by_rows(self, cx, p.caret, lines));
}

// The end of line `line`, before its '\n'.
fn sz line_end(Editor* self, sz line) @private {
	rope::Rope* r = &self.buffer.text;
	return line + 1 < r.line_count() ? r.line_start(line + 1) - 1 : r.len();
}

fn sz char_before(Editor* self, sz at) @private {
	if (at == 0) return 0;
	at--;
	while (at > 0 && conv::is_cont(self.buffer.text.byte_at(at))) at--;
	return at;
}

// The start of the word before `at`, past the spaces and punctuation in between; words as in the text field.
fn sz word_before(Editor* self, sz at) @private {
	while (at > 0 && !is_word_byte(self.buffer.text.byte_at(at - 1))) at = char_before(self, at);
	while (at > 0 && is_word_byte(self.buffer.text.byte_at(at - 1))) at = char_before(self, at);
	return at;
}

// The end of the word after `at`, past the spaces and punctuation in between.
fn sz word_after(Editor* self, sz at) @private {
	sz len = self.buffer.text.len();
	while (at < len && !is_word_byte(self.buffer.text.byte_at(at))) at = char_after(self, at);
	while (at < len && is_word_byte(self.buffer.text.byte_at(at))) at = char_after(self, at);
	return at;
}

fn sz char_after(Editor* self, sz at) @private {
	sz len = self.buffer.text.len();
	if (at >= len) return len;
	at++;
	while (at < len && conv::is_cont(self.buffer.text.byte_at(at))) at++;
	return at;
}

<*
 The place `rows` rows up or down from `at`, as the editor wraps its lines, at the same x as `at` or the row's end; the
 first or last line's start or end when there is no such row.
*>
fn sz by_rows(Editor* self, Cx* cx, sz at, sz rows) @private => @pool() {
	rope::Rope* r = &self.buffer.text;
	sz line = r.line_of(at);
	TextLayout layout = line_layout(self, cx, line);
	float x = layout.position_of(at - r.line_start(line)).x;
	sz row = layout.line_of(at - r.line_start(line)) + rows;
	while (row < 0) {
		if (line == 0) return 0;
		line--;
		layout = line_layout(self, cx, line);
		row += (sz)layout.lines.len;
	}
	while (row >= layout.lines.len) {
		if (line + 1 >= r.line_count()) return r.len();
		row -= (sz)layout.lines.len;
		line++;
		layout = line_layout(self, cx, line);
	}
	return r.line_start(line) + layout.offset_at(x, (row + 0.5f) * layout.line_spacing);
}

// Sorts the selections and merges those that touch or overlap, keeping `primary` on the one it was in.
fn void normalize(Editor* self) @private {
	Selection p = self.selections[self.primary];
	sz n = self.selections.len();
	// by start; an insertion sort, since the list is short and nearly sorted
	insertionsort(
		&self.selections,
		fn int (Selection a, Selection b) => low(a) < low(b) ? -1 : low(a) > low(b) ? 1 : 0
	);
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
	hand_hook_data(self);
	if (!(back ? self.buffer.undo() : self.buffer.redo())) return;
	self.revision++;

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

<* Room kept on the right of wrapped lines for the scroll bar, in logical pixels. *>
const float WRAP_MARGIN @private = 16;

// How text in the editor is set, for measuring it as it is drawn.
// The rows are measured with the `line_height` they are drawn with, which they take from the box of the editor's own.
fn Style text_style(Editor* self, Cx* cx) @private {
	return {
		.font = self.font,
		.font_size = self.font_size ?: cx.theme().font_size.md,
		.line_height = self.look.own_box ? self.look.box.line_height : 0
	};
}

<*
 Line `line` laid out as the editor shows it, wrapped to `wrap_width`, with the composition in it when it holds the
 primary caret; it lives in the temp allocator.
*>
fn TextLayout line_layout(Editor* self, Cx* cx, sz line) @private {
	rope::Rope* r = &self.buffer.text;
	String s = r.copy(tmem, r.line_start(line), line_end(self, line));
	sz at = composition_at(self, line);
	if (at >= 0) s = s[:at].tconcat(self.composition.str_view()).tconcat(s[at..]);
	return cx.layout_text(s, self.wrap_width, text_style(self, cx));
}

// All of a text that was `old_len` bytes long, ending at line `old_line` and column `old_column`, changed into `text`.
fn rope::Change whole_change(rope::Rope* text, sz old_len, sz old_line, sz old_column) @private {
	sz last = text.line_count() - 1;
	return {
		.old_end = old_len,
		.new_end = text.len(),
		.old_end_line = old_line,
		.new_end_line = last,
		.old_end_column = old_column,
		.new_end_column = text.len() - text.line_start(last),
	};
}

// Where the composition shows in line `line`, as an offset in it, or -1 when it does not show there.
fn sz composition_at(Editor* self, sz line) @private {
	if (!self.composition.len()) return -1;
	sz caret = self.selections[self.primary].caret;
	rope::Rope* r = &self.buffer.text;
	return r.line_of(caret) == line ? caret - r.line_start(line) : -1;
}

// Selection `s` moved to where it shows in a line whose composition starts at `at` in the text, `len` bytes long.
fn Selection past_composition(Selection s, sz at, sz len) @private {
	if (s.anchor > at) s.anchor += len;
	if (s.caret > at) s.caret += len;
	return s;
}

// Scrolls so the primary caret shows.
fn void reveal_primary(Editor* self, Cx* cx) @private {
	if (!self.row_height || self.rows.len() != self.buffer.text.line_count()) return; // not rendered yet
	sz caret = self.selections[self.primary].caret;
	sz line = self.buffer.text.line_of(caret);
	@pool() {
		float[<2>] p = line_layout(self, cx, line).position_of(caret - self.buffer.text.line_start(line));
		self.scroll.reveal(self.text_left + p.x, self.text_top + self.rows.top(line) + p.y, 2, self.row_height);
	};
}

<*
 The editor's `on_pointer_down`: a press places the caret, with Shift extends the selection, with Alt adds a caret;
 a double press selects a word and a triple press a line. Moving with the button down selects up to the pointer.
*>
fn void Editor.press(&self, Cx* cx, PointerEvent event) {
	rope::Rope* r = &self.buffer.text;
	if (event.button != qbui::LEFT_BUTTON || self.rows.len() != r.line_count()) return cx.skip_render();
	close_completion(self);
	sz at = offset_at_point(self, cx, event);
	switch {
		case event.mods.alt: self.add_caret(at);
		case event.mods.shift:
			self.selections[self.primary].caret = at;
			normalize(self);
		case event.clicks >= 2:
			self.drag_origin = unit_at(self, at, event.clicks);
			self.set_caret(self.drag_origin[1], self.drag_origin[0]);
		default: self.set_caret(at);
	}
	self.dragging = !event.mods.alt;
	self.drag_clicks = event.mods.shift ? 1 : math::min(event.clicks, 3u);
	self.typing = false;
	self.caret_hidden = false;
}

<* The editor's `on_pointer_move`: while a press drags, the primary caret follows the pointer. *>
fn void Editor.drag(&self, Cx* cx, PointerEvent event) {
	if (!self.dragging || self.rows.len() != self.buffer.text.line_count()) {
		stop_drag_scroll(self, cx);
		if (!self.dragging && self.rows.len() == self.buffer.text.line_count()) return track_hover(self, cx, event);
		return cx.skip_render();
	}
	self.drag_event = event;
	bool outside = event.y < 0 || event.y > self.scroll.view_h || event.x < self.text_left
		|| event.x > self.scroll.view_w;
	if (!outside) {
		stop_drag_scroll(self, cx);
	} else if (!(ulong)self.drag_timer) {
		self.drag_timer = cx.send_every(DRAG_SCROLL_EVERY, EditorMsg.DRAG_SCROLL);
	}
	sz at = offset_at_point(self, cx, event);
	Selection* p = &self.selections[self.primary];
	if (self.drag_clicks < 2) {
		p.caret = at;
	} else {
		sz[2] unit = unit_at(self, at, self.drag_clicks);
		rope::Rope* r = &self.buffer.text;
		foreach (&o : self.drag_origin) {
			*o = math::min(*o, r.len()); // the text may have shrunk
			while (*o > 0 && *o < r.len() && conv::is_cont(r.byte_at(*o))) (*o)--; // to a character's start
		}
		bool back = unit[0] < self.drag_origin[0];
		p.anchor = back ? self.drag_origin[1] : self.drag_origin[0];
		p.caret = back ? unit[0] : math::max(unit[1], self.drag_origin[1]);
	}
	normalize(self);
	reveal_primary(self, cx);
}

<* The editor's `on_pointer_up`: ends a drag. *>
fn void Editor.release(&self, Cx* cx, PointerEvent event) {
	self.dragging = false;
	stop_drag_scroll(self, cx);
	cx.skip_render();
}

<*
 Show `text` in a popup at `hover_at`, as the app's answer to `hover_asked`; empty closes it. `runs` paint parts of it
 their own way, as `cx.styled_text` does, such as code colored and set in the editor's `font`, and Markdown the app
 parsed. Both are copied. Render the
 editor again to show it, as `handle.notify(cx)` does.
 @require qbui::is_sorted(runs) : "runs are sorted by start and do not overlap"
*>
fn void Editor.show_hover(&self, String text, TextRun[] runs = { }) {
	close_hover(self);
	if (self.hover_at < 0 || !text.len) return;
	self.hover_text = text.copy(self.allocator);
	if (runs.len) self.hover_runs = alloc::clone_slice(self.allocator, runs);
}

<*
 Send the message, or run the method, given as `cx.on_click` takes them, when the pointer rests on the text for
 HOVER_DELAY;
 `hover_at` is the byte under it, and the app answers with `show_hover`. Call it in the render that places the editor.
*>
macro void Handle{Editor}.on_hover_asked(
	self,
	Cx* cx,
	...
) => cx.keep(&self.peek(cx).hover_asked, cx.handler(...$vaarg));

// The editor's `on_hover`: the pointer leaving the text forgets where it rested.
fn void Editor.pointer_over(&self, Cx* cx, bool over) {
	if (over) return cx.skip_render();
	if ((ulong)self.hover_timer) cx.cancel_timer(self.hover_timer);
	self.hover_timer = (TimerId)0;
	self.hover_pending = -1;
	if (self.hover_text.len) {
		cx.repaint(); // only the editor shows the popup
	} else {
		cx.skip_render();
	}
	close_hover(self);
}

// A pointer move without a drag: wait for it to rest, and close the popup once it leaves the word it was shown for.
fn void track_hover(Editor* self, Cx* cx, PointerEvent event) @private {
	if (!self.hover_asked.envelope.deliver) return cx.skip_render(); // no app listens
	sz at = event.x < self.text_left ? -1 : offset_at_point(self, cx, event);
	bool shown = self.hover_text.len > 0;
	if (shown) {
		sz[2] word = unit_at(self, self.hover_at, 2);
		if (at >= word[0] && at <= word[1]) return cx.skip_render();
		close_hover(self);
	}
	if (at != self.hover_pending) {
		self.hover_pending = at;
		if ((ulong)self.hover_timer) cx.cancel_timer(self.hover_timer);
		self.hover_timer = (TimerId)0;
		if (at >= 0) self.hover_timer = cx.send_after(HOVER_DELAY, EditorMsg.HOVER);
	}
	if (shown) {
		cx.repaint(); // the popup closed, which only the editor shows
	} else {
		cx.skip_render();
	}
}

fn void close_hover(Editor* self) @private {
	self.hover_text.free(self.allocator);
	self.hover_text = { };
	alloc::free(self.allocator, self.hover_runs.ptr);
	self.hover_runs = { };
}

// The hover text, in a popup under the box it is made in.
fn void hover_popup(Editor* self, Cx* cx) @private {
	Theme* t = cx.theme();
	Style box = {
		.max_w = 480,
		.px = t.space * 2,
		.py = t.space,
		.bg = t.popover,
		.border = 1,
		.border_color = t.border,
		.rounded = t.radius.sm,
		.shadow = t.shadow,
	};
	cx.@popup({ .side = BELOW, .gap = 2 }, box) {
		cx.styled_text(self.hover_text, self.hover_runs, { .color = t.text, .font_size = t.font_size.sm });
	};
}

fn void stop_drag_scroll(Editor* self, Cx* cx) @private {
	if ((ulong)self.drag_timer) cx.cancel_timer(self.drag_timer);
	self.drag_timer = (TimerId)0;
}

// The word (`clicks` 2) or the line with its '\n' (3) that byte `at` is in, as [start, end).
fn sz[2] unit_at(Editor* self, sz at, uint clicks) @private {
	rope::Rope* r = &self.buffer.text;
	if (clicks >= 3) {
		sz line = r.line_of(at);
		return { r.line_start(line), line + 1 < r.line_count() ? r.line_start(line + 1) : r.len() };
	}
	// the word `at` is in, or the one it ends; empty between words
	sz start = at < r.len() && is_word_byte(r.byte_at(at)) ? char_after(self, at) : at;
	sz from = start > 0 && is_word_byte(r.byte_at(start - 1)) ? word_before(self, start) : at;
	return { from, from < at || start > at ? word_after(self, from) : at };
}

// The byte nearest to the pointer of `event`, from the lines as last measured; points past the text land on its ends.
fn sz offset_at_point(Editor* self, Cx* cx, PointerEvent event) @private {
	rope::Rope* r = &self.buffer.text;
	float y = math::max(event.y + self.scroll.y - self.text_top, 0f);
	sz line = self.rows.row_at(y);
	if (line >= r.line_count()) return r.len();
	@pool() {
		TextLayout layout = line_layout(self, cx, line);
		sz at = layout.offset_at(event.x + self.scroll.x - self.text_left, y - self.rows.top(line));
		sz composed = composition_at(self, line);
		if (composed >= 0 && at > composed) at = math::max(at - self.composition.len(), composed); // not in the rope
		return r.line_start(line) + at;
	};
}

// Measures the lines in view at the wrap width, after starting the heights over when the lines or the width changed.
fn void measure_rows(Editor* self, Cx* cx, float width) @private {
	sz count = self.buffer.text.line_count();
	if (self.rows.len() != count || width != self.wrap_width) {
		// shortcut: an edit that adds or removes lines forgets every measured height, until long wrapped files need them
		self.rows.reset(count, self.row_height);
		self.wrap_width = width;
	}
	float view = self.scroll.view_h > 0 ? self.scroll.view_h : qbui::LIST_FIRST_VIEW;
	for (sz line = self.rows.row_at(
		self.scroll.y
	); line < count && self.rows.top(line) < self.scroll.y + view; line++) {
		self.rows.set(line, math::max(line_layout(self, cx, line).lines.len, (sz)1) * self.row_height);
	}
}

fn void Editor.render(&self, Cx* cx) {
	Theme* theme = cx.theme();
	if (self.look_of) self.look = self.look_of(theme);
	if (self.completion_look_of) self.completion_look = self.completion_look_of(theme);
	bool focused = cx.has_focus();
	if (focused && !(ulong)self.blink) self.blink = cx.send_every(CARET_BLINK, EditorMsg.BLINK);
	if (!focused && (ulong)self.blink) {
		cx.cancel_timer(self.blink);
		self.blink = (TimerId)0;
		self.caret_hidden = false;
		self.composition.clear(); // the input method let go of it with the focus
	}

	if (!cx.fonts().loaded) return cx.box({ .grow = 1, .bg = theme.surface }); // nothing to lay text out with

	rope::Rope* r = &self.buffer.text;
	Style text = text_style(self, cx);
	@pool() {
		TextLayout digits = cx.layout_text(string::tformat("%d", r.line_count()), float::inf, text);
		self.row_height = digits.line_spacing;
		float gutter = self.hide_line_numbers ? 0 : digits.lines[0].width;
		float gap = self.hide_line_numbers ? 0 : GUTTER_GAP;
		Style box = { .bg = theme.surface };
		if (self.look.own_box) box = self.look.box;
		float right = box.layout().padding.right;
		float marks = self.marker ? self.marker_width : 0;
		self.text_left = box.layout().padding.left + marks + gutter + gap;
		self.text_top = box.layout().padding.top;
		// the width of the last layout; lines do not wrap before the first
		float width = self.wrap && self.scroll.view_w > 0 ? self.scroll.view_w - self.text_left - right - WRAP_MARGIN
			: float::inf;
		measure_rows(self, cx, math::max(width, 1f));
		if (self.revealing && self.scroll.view_h > 0) {
			self.revealing = false;
			reveal_primary(self, cx);
			measure_rows(self, cx, math::max(width, 1f)); // the lines scrolled into view
		}
		Color highlight = look_color(self.look.selection, theme.selection);
		if (!focused) highlight.a /= 2;
		Color text_color = look_color(self.look.text, theme.text);
		Color caret_color = focused && !self.caret_hidden ? look_color(self.look.caret, text_color) : { 0, 0, 0, 0 };
		Color faint = look_color(self.look.muted, theme.muted); // of whitespace marks and indent guides
		faint.a /= 2;
		sz[2] brackets = self.match_brackets ? bracket_pair(self) : { -1, -1 };
		box.grow = 1;
		box.color = text_color;
		box.font = self.font;
		box.font_size = text.font_size;
		box.focusable = true;
		box.takes_tab = true;
		box.cursor = TEXT;

		cx.@list(
			&self.scroll,
			&self.rows,
			box,
			cx.on_key_down(&Editor.press_key),
			cx.on_text(&Editor.type_text),
			cx.on_pointer_down(&Editor.press),
			cx.on_pointer_move(&Editor.drag),
			cx.on_pointer_up(&Editor.release),
			cx.on_hover(&Editor.pointer_over) ; sz row
		) {
			sz start = r.line_start(row);
			sz end = line_end(self, row);
			TextLayout layout = line_layout(self, cx, row);
			sz composed = composition_at(self, row);
			sz added = composed >= 0 ? self.composition.len() : 0;
			end += added;
			cx.@div({ .flex = ROW, .align = START, .h = self.rows.height(row) }) {
				if (marks) {
					cx.@div({ .flex = ROW, .align = CENTER, .justify = CENTER, .w = marks, .h = self.row_height }) {
						self.marker(self.hook_data, cx, row);
					};
				}
				if (!self.hide_line_numbers) {
					// right-aligned, so the ones line up under the widest number
					cx.@div({ .flex = ROW, .justify = END, .w = gutter }) {
						cx.text(
							string::tformat("%d", row + 1),
							{ .color = look_color(self.look.muted, theme.muted), .nowrap = true }
						);
					};
					cx.box({ .w = GUTTER_GAP });
				}
				cx.@div({ .flex = COLUMN, .align = START, .grow = 1 }) {
					foreach (i, s : self.selections) {
						if (composed >= 0) {
							s = past_composition(s, start + composed, added);
							if (i == self.primary) {
								sz[2] t = self.composition_target;
								s.caret = s.anchor = start + composed + (t[1] > t[0] ? t[1] : added);
							}
						}
						if (high(s) < start || low(s) > end) continue;
						push_selection(self, cx, &layout, s, start, end, highlight);
						if (s.caret >= start && s.caret <= end) {
							float[<2>] p = layout.position_of(s.caret - start);
							Style bar = {
								.w = 2,
								.h = self.row_height,
								.bg = caret_color,
								.overlay = true,
								.x = p.x,
								.y = p.y
							};
							bar.text_caret = i == self.primary; // input method candidates go to the primary caret
							if (i == self.primary && self.completing) {
								cx.@div(bar) {
									completion_popup(self, cx);
								};
							} else {
								cx.box(bar);
							}
						}
					}
					if (self.hover_text.len && self.hover_at >= start && self.hover_at <= end) {
						float[<2>] p = layout.position_of(self.hover_at - start);
						cx.@div({ .w = 1, .h = self.row_height, .overlay = true, .x = p.x, .y = p.y }) {
							hover_popup(self, cx);
						};
					}
					if (self.show_whitespace != NONE) push_whitespace(self, cx, &layout, start, composed, added, faint);
					if (self.show_indent_guides) push_indent_guides(self, cx, &layout, self.rows.height(row), faint);
					foreach (at : brackets) {
						if (at < start || at >= end - added) continue;
						sz i = at - start;
						if (composed >= 0 && i >= composed) i += added;
						push_outline(self, cx, &layout, i, look_color(self.look.muted, theme.muted));
					}
					if (composed >= 0) {
						// underlined as input methods show it: thin under all of it, thick under the part converted now
						push_underline(self, cx, &layout, composed, composed + added, 1);
						sz[2] t = self.composition_target;
						if (t[1] > t[0]) push_underline(self, cx, &layout, composed + t[0], composed + t[1], 2);
					}
					// as wide as the rows were measured at, so it wraps where they did
					Style line = {
						.nowrap = !self.wrap,
						.w = self.wrap && self.wrap_width < float::inf ? self.wrap_width : 0
					};
					if (self.highlight) {
						List{TextRun} runs;
						runs.tinit();
						String own = added ? layout.text[:composed].tconcat(layout.text[composed + added..])
							: layout.text;
						self.highlight(self.hook_data, self, cx.theme(), row, own, &runs);
						foreach (&run : runs) {
							run.font = 0; // carets and wrapping are measured in the editor's font
							if (!added) continue;
							if (run.start >= composed) run.start += added;
							if (run.end > composed) run.end += added;
						}
						cx.styled_text(layout.text, runs.array_view(), line);
					} else {
						cx.text(layout.text, line);
					}
				};
			};
		};
	};
}

// Faint marks on the spaces (a dot) and tabs (a line across the tab's width) that `show_whitespace` picks, of the line
// at byte `start` laid out as `layout`, which holds `added` bytes of composition at `composed`.
fn void push_whitespace(
	Editor* self,
	Cx* cx,
	TextLayout* layout,
	sz start,
	sz composed,
	sz added,
	Color color
) @private {
	String s = layout.text;
	sz lead = 0;
	while (lead < s.len && is_blank(s[lead])) lead++;
	sz trail = s.len;
	while (trail > lead && is_blank(s[trail - 1])) trail--;
	foreach (at, c : s) {
		if (!is_blank(c)) continue;
		switch (self.show_whitespace) {
			case SELECTION:
				if (composed >= 0 && at >= composed && at < composed + added) continue; // not in the rope
				if (!selected(self, start + (composed >= 0 && at >= composed ? at - added : at))) continue;
			case BOUNDARY:
				bool alone = c == ' ' && at > lead && at < trail && !is_blank(s[at - 1]) && !is_blank(s[at + 1]);
				if (alone) continue;
			default:
		}
		float[<2>] p = layout.position_of(at);
		float w = layout.prefix[at + 1] - layout.prefix[at];
		float y = p.y + self.row_height / 2;
		Style mark = c == ' ' ? { .w = 2, .h = 2, .x = p.x + w / 2 - 1, .y = y - 1 }
			: { .w = w * 0.7f, .h = 1, .x = p.x + w * 0.15f, .y = y };
		mark.bg = color;
		mark.overlay = true;
		cx.box(mark);
	}
}

fn bool is_blank(char c) @private => c == ' ' || c == '\t';

// How far `bracket_pair` looks for a match, in bytes.
const sz BRACKET_REACH @private = 50_000;

// The bracket just before the primary caret, or else just after it, and the bracket that pairs with it, as byte
// offsets; { -1, -1 } when there is none. Brackets in strings and comments count too.
fn sz[2] bracket_pair(Editor* self) @private {
	rope::Rope* r = &self.buffer.text;
	sz caret = self.caret();
	foreach (at : (sz[2]) { caret - 1, caret }) {
		if (at < 0 || at >= r.len()) continue;
		char c = r.byte_at(at);
		sz kind = -1;
		foreach (k, b : "([{)]}") if (b == c) kind = k;
		if (kind < 0) continue;
		char open = "([{"[kind % 3];
		char close = ")]}"[kind % 3];
		sz step = kind < 3 ? 1 : -1;
		sz depth = 0;
		// shortcut: a pair further apart than BRACKET_REACH is not found, until a syntax tree can tell
		for (sz i = at; i >= 0 && i < r.len() && math::abs(i - at) <= BRACKET_REACH; i += step) {
			char b = r.byte_at(i);
			if (b == open) depth += step;
			if (b == close) depth -= step;
			if (depth == 0) return { at, i };
		}
	}
	return { -1, -1 };
}

// An outline around byte `at` of the line laid out as `layout`.
fn void push_outline(Editor* self, Cx* cx, TextLayout* layout, sz at, Color color) @private {
	float[<2>] p = layout.position_of(at);
	float w = layout.prefix[at + 1] - layout.prefix[at];
	cx.box({ .w = w, .h = self.row_height, .x = p.x, .y = p.y, .border = 1, .border_color = color, .overlay = true });
}

// Whether byte `at` is inside one of the selections.
fn bool selected(Editor* self, sz at) @private {
	foreach (s : self.selections) if (at >= low(s) && at < high(s)) return true;
	return false;
}

// Faint lines `height` tall where each indent level of the line's leading whitespace starts: every `tab_width` spaces,
// or at each tab.
fn void push_indent_guides(Editor* self, Cx* cx, TextLayout* layout, float height, Color color) @private {
	sz level = self.tab_width ?: 4;
	sz column = 0;
	foreach (at, c : layout.text) {
		if (c != ' ' && c != '\t') break;
		if (column % level == 0) cx.box({ .w = 1, .h = height, .bg = color, .overlay = true, .x = layout.prefix[at] });
		column = c == '\t' ? (column / level + 1) * level : column + 1;
	}
}

// Lines `thickness` high under bytes [a, b) of the wrapped line laid out as `layout`, one per row they cover.
fn void push_underline(Editor* self, Cx* cx, TextLayout* layout, sz a, sz b, float thickness) @private {
	foreach (k, l : layout.lines) {
		if (b <= l.start || a >= l.end) continue;
		float left = layout.prefix[math::max(a, l.start)] - layout.prefix[l.start];
		float right = layout.prefix[math::min(b, l.end)] - layout.prefix[l.start];
		cx.box(
			{
				.w = right - left,
				.h = thickness,
				.bg = cx.theme().text,
				.overlay = true,
				.x = left,
				.y = (float)(k + 1) * self.row_height - thickness
			}
		);
	}
}

// The boxes of selection `s` on the wrapped line from `start` to `end` laid out as `layout`, one per row it covers.
fn void push_selection(Editor* self, Cx* cx, TextLayout* layout, Selection s, sz start, sz end, Color color) @private {
	if (low(s) == high(s)) return;
	sz a = math::max(low(s), start) - start;
	sz b = math::min(high(s), end) - start;
	foreach (k, l : layout.lines) {
		sz next = k + 1 < layout.lines.len ? layout.lines[k + 1].start : layout.text.len + 1;
		if (b < l.start || a >= next) continue;
		float left = layout.prefix[math::max(a, l.start)] - layout.prefix[l.start];
		float right = layout.prefix[math::min(b, l.end)] - layout.prefix[l.start];
		// a selection that goes on past the row shows the rest of it, or the line break, as a space's width
		if (high(
			s
		) > end && k + 1
			== layout.lines.len || b > l.end && k + 1 < layout.lines.len) right += cx.theme().font_size.md / 2;
		if (right <= left) continue;
		cx.box(
			{
				.w = right - left,
				.h = self.row_height,
				.bg = color,
				.overlay = true,
				.x = left,
				.y = k * self.row_height
			}
		);
	}
}
