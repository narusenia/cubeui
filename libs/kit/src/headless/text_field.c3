// A one-line text field: an entity that edits its text with the keyboard, the clipboard and input methods.
module qbui::kit::headless;
import qbui, qbui::entity, qbui::keymap, std::time, std::math, std::collections::list;

<*
 What a key press does in a text field or the styled kit's editor; their keymaps bind chords to these. The editor
 does every one; a text field, one line with one caret, ignores the lines, the carets, NEWLINE, TAB and COMPLETE.
*>
enum TextAction {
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
	WORD_LEFT, // to the start of the word before the caret
	WORD_RIGHT, // to the end of the word after the caret
	SELECT_WORD_LEFT,
	SELECT_WORD_RIGHT,
	DELETE_WORD_LEFT,
	DELETE_WORD_RIGHT,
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
	COMPLETE, // open the completion list of the word before the caret
}

<*
 The action named `name`, its enum name in any case ("delete_word_left" or "DELETE_WORD_LEFT"), as key binding files
 write them; NOT_FOUND for any other name.
*>
fn TextAction? text_action_named(String name) {
	foreach (i, n : TextAction::names) {
		if (n.compare_to_ignore_case(name) == 0) return TextAction::from_ordinal(i);
	}
	return NOT_FOUND~;
}

<* Messages a text field sends itself. *>
enum TextFieldMsg {
	BLINK,
}

<* How often the caret blinks on or off. *>
const Duration CARET_BLINK = qbui::ms(530);

<* How many edits a text field can undo. *>
const sz UNDO_LIMIT = 100;

<* The text and selection before an edit, kept for undo and redo. *>
struct TextSnapshot {
	String value;
	sz caret, anchor;
}

<*
 A one-line text field. Make one with `text_field`, create it as an entity, place it with `cx.view(handle)` and
 read what was typed with `text`. It takes the focus when pressed or reached with Tab; its keymap can be bound
 over (`field.keymap.bind("ctrl+h", BACKSPACE)`).
*>
struct TextField {
	Allocator allocator;
	DString value;
	sz caret; // byte offset in value, on a character boundary
	sz anchor; // the other end of the selection; equal to caret when nothing is selected
	DString composition; // an input method's text not yet committed, shown in place of the selection
	sz[2] composition_target; // the part of the composition the input method converts now, as byte offsets in it
	keymap::Keymap{TextAction} keymap;
	String placeholder; // shown while the field is empty
	float width; // in logical pixels; 0 = as wide as its parent lets it grow
	TextLook look; // its box and colors in place of the theme's
	TextLookOf look_of; // when set, makes `look` from the theme on each render
	TimerId blink; // 0 while the field has no focus
	bool caret_hidden; // the off half of a blink
	List{TextSnapshot} undo; // oldest first
	List{TextSnapshot} redo;
	bool typing; // the last edit was typed text, which the next typed text joins in one undo step
	bool dragging; // the left button went down in the field with one or two clicks and is still down
	bool drag_words; // the drag began with a double press, so it extends by words from `drag_origin`
	sz[2] drag_origin; // the word the double press selected
	Measure view; // the part of the field the text shows in, from the last layout
	float offset; // how far the text is scrolled left to keep the caret in view, in logical pixels
	float text_left; // the border and padding before the text, as the last render laid them out
	ulong revision; // counts the changes to the text
	Kept changed; // sent when the user changes the text; see `on_change`
}

<*
 Send the message of `on` (from `cx.on_click` or `cx.handler`) when the user changes the text. Call it in the render
 that places the
 component: `self.text_field.on_change(cx, cx.handler(&Main.text_field_changed));`. Values set from code send nothing.
*>
fn void entity::Handle{TextField}.on_change(self, Cx* cx, On on) => cx.keep(&self.peek(cx)!!.changed, on);

<* A text field holding `text`, with its default keymap; its memory comes from `allocator`. *>
fn TextField text_field(String text = "", String placeholder = "", float width = 0, Allocator allocator = mem) {
	TextField f = { .allocator = allocator, .placeholder = placeholder.copy(allocator), .width = width };
	f.value.init(allocator);
	f.value.append(text);
	f.caret = f.anchor = text.len;
	f.composition.init(allocator);
	f.keymap.init(allocator);
	f.undo.init(allocator);
	f.redo.init(allocator);
	foreach (binding : DEFAULT_TEXT_KEYS) f.keymap.bind(binding.chord, binding.action)!!;
	return f;
}

struct TextKey @private {
	String chord;
	TextAction action;
}

const TextKey[*] DEFAULT_TEXT_KEYS @private = {
	{ "left", LEFT },
	{ "right", RIGHT },
	{ "home", HOME },
	{ "end", END },
	{ "cmd+left", HOME },
	{ "cmd+right", END },
	{ "shift+left", SELECT_LEFT },
	{ "shift+right", SELECT_RIGHT },
	{ "shift+home", SELECT_HOME },
	{ "shift+end", SELECT_END },
	{ "cmd+shift+left", SELECT_HOME },
	{ "cmd+shift+right", SELECT_END },
	{ "primary+a", SELECT_ALL },
	{ "alt+left", WORD_LEFT }, // macOS
	{ "alt+right", WORD_RIGHT },
	{ "ctrl+left", WORD_LEFT }, // Linux and Windows
	{ "ctrl+right", WORD_RIGHT },
	{ "alt+shift+left", SELECT_WORD_LEFT },
	{ "alt+shift+right", SELECT_WORD_RIGHT },
	{ "ctrl+shift+left", SELECT_WORD_LEFT },
	{ "ctrl+shift+right", SELECT_WORD_RIGHT },
	{ "backspace", BACKSPACE },
	{ "delete", DELETE },
	{ "alt+backspace", DELETE_WORD_LEFT },
	{ "ctrl+backspace", DELETE_WORD_LEFT },
	{ "primary+c", COPY },
	{ "primary+x", CUT },
	{ "primary+v", PASTE },
	{ "primary+z", UNDO },
	{ "primary+shift+z", REDO },
	{ "ctrl+y", REDO },
};

<* Free the text, the composition, the keymap and the undo history. *>
fn void TextField.free(&self) {
	self.value.free();
	self.composition.free();
	self.keymap.free();
	self.placeholder.free(self.allocator);
	clear_snapshots(self, &self.undo);
	clear_snapshots(self, &self.redo);
	self.undo.free();
	self.redo.free();
	self.changed.free();
}

<* Put `text` in place of everything, with no undo history and the caret at the end; sends no change. *>
fn void TextField.set_text(&self, String text) {
	self.value.clear();
	self.value.append(text);
	self.caret = self.anchor = text.len;
	self.composition.clear();
	clear_snapshots(self, &self.undo);
	clear_snapshots(self, &self.redo);
	self.typing = false;
	self.dragging = false;
	self.offset = 0;
	self.revision++;
}

<* The text in the field; valid until it changes. *>
fn String TextField.text(&self) => self.value.str_view();

<* The selected bytes, as [start, end). *>
fn sz[2] TextField.selection(
	&self
) => self.caret < self.anchor ? { self.caret, self.anchor } : { self.anchor, self.caret };

<* The field's `on_key_down`: runs the action its keymap binds the key to; other keys go on up the tree. *>
fn void TextField.press_key(&self, Cx* cx, KeyEvent event) {
	if (self.composition.len()) return; // the input method has the keys
	TextAction? action = self.keymap.lookup(event);
	if (catch action) {
		cx.propagate();
		cx.skip_render();
		return;
	}
	if (action != UNDO && action != REDO) self.typing = self.typing && action == COPY;
	self.act(cx, action);
	self.caret_hidden = false;
}

<* The field's `on_text`: inserts typed text, or shows an input method's composition. *>
fn void TextField.type_text(&self, Cx* cx, TextEvent event) {
	self.composition.clear();
	if (event.composing) {
		self.composition.append(event.text);
		self.composition_target = { 0, 0 };
		sz start = event.selection_start;
		sz end = start + (sz)event.selection_length;
		if (start >= 0 && end <= event.text.len) self.composition_target = { start, end };
	} else if (event.text.len) {
		// an empty commit only ends the composition
		ulong before = self.revision;
		edit(self, event.text, typed: true);
		if (self.revision != before) cx.send(self.changed);
	}
	self.caret_hidden = false;
}

fn void TextField.update(&self, Cx* cx, TextFieldMsg msg) {
	self.caret_hidden = !self.caret_hidden;
	cx.repaint(); // the views that read the field show the same
}

<* Do `action` to the text, the caret or the clipboard. *>
fn void TextField.act(&self, Cx* cx, TextAction action) {
	ulong before = self.revision;
	defer if (self.revision != before) cx.send(self.changed);
	String s = self.text();
	sz[2] sel = self.selection();
	switch (action) {
		case LEFT: self.caret = self.anchor = sel[0] != sel[1] ? sel[0] : previous_char(s, self.caret);
		case RIGHT: self.caret = self.anchor = sel[0] != sel[1] ? sel[1] : next_char(s, self.caret);
		case HOME: self.caret = self.anchor = 0;
		case END: self.caret = self.anchor = s.len;
		case SELECT_LEFT: self.caret = previous_char(s, self.caret);
		case SELECT_RIGHT: self.caret = next_char(s, self.caret);
		case SELECT_HOME: self.caret = 0;
		case SELECT_END: self.caret = s.len;
		case SELECT_ALL:
			self.anchor = 0;
			self.caret = s.len;
		case WORD_LEFT: self.caret = self.anchor = sel[0] != sel[1] ? sel[0] : previous_word(s, self.caret);
		case WORD_RIGHT: self.caret = self.anchor = sel[0] != sel[1] ? sel[1] : next_word(s, self.caret);
		case SELECT_WORD_LEFT: self.caret = previous_word(s, self.caret);
		case SELECT_WORD_RIGHT: self.caret = next_word(s, self.caret);
		case BACKSPACE: edit(self, "", from: sel[0] == sel[1] ? previous_char(s, self.caret) : self.anchor);
		case DELETE: edit(self, "", from: sel[0] == sel[1] ? next_char(s, self.caret) : self.anchor);
		case DELETE_WORD_LEFT: edit(self, "", from: sel[0] == sel[1] ? previous_word(s, self.caret) : self.anchor);
		case DELETE_WORD_RIGHT: edit(self, "", from: sel[0] == sel[1] ? next_word(s, self.caret) : self.anchor);
		case COPY: if (sel[0] != sel[1]) cx.copy(s[sel[0]:sel[1] - sel[0]]);
		case CUT:
			if (sel[0] == sel[1]) break;
			cx.copy(s[sel[0]:sel[1] - sel[0]]);
			edit(self, "");
		case PASTE:
			@pool() {
				// one line: a pasted line break ends the text
				String pasted = cx.paste(tmem);
				sz end = pasted.index_of_char('\n') ?? pasted.len;
				edit(self, pasted[:end].trim_right("\r"));
			};
		case UNDO: step(self, &self.undo, &self.redo);
		case REDO: step(self, &self.redo, &self.undo);
		default:  // the editor's lines, carets and completion
	}
}

<* Put `text` in place of the selection, with the caret after it. *>
fn void TextField.replace_selection(&self, String text) {
	sz[2] sel = self.selection();
	@pool() {
		String s = self.text();
		String rest = s[sel[1]..].tcopy();
		self.value.chop(sel[0]);
		self.value.append(text);
		self.value.append(rest);
	};
	self.caret = self.anchor = sel[0] + text.len;
}

<*
 Replace the selection, or the text from `from` to the caret, with `text` as one undo step; typed text joins the
 step of the text typed just before it.
*>
fn void edit(TextField* self, String text, bool typed = false, sz from = -1) @private {
	if (!text.len && (from >= 0 ? from : self.anchor) == self.caret) return; // nothing to delete, nothing to undo
	if (!typed || !self.typing) {
		if (self.undo.len() == UNDO_LIMIT) free_snapshot(self, self.undo.pop_first()!!);
		self.undo.push(snapshot(self));
	}
	clear_snapshots(self, &self.redo);
	self.typing = typed;
	if (from >= 0) self.anchor = from;
	self.replace_selection(text);
	self.revision++;
}

// Go back to the newest snapshot of `from`, keeping the present one in `to`.
fn void step(TextField* self, List{TextSnapshot}* from, List{TextSnapshot}* to) @private {
	if (!from.len()) return;
	to.push(snapshot(self));
	TextSnapshot back = from.pop()!!;
	self.value.clear();
	self.value.append(back.value);
	self.caret = back.caret;
	self.anchor = back.anchor;
	free_snapshot(self, back);
	self.typing = false;
	self.revision++;
}

fn TextSnapshot snapshot(TextField* self) @private => { self.text().copy(self.allocator), self.caret, self.anchor };

fn void free_snapshot(TextField* self, TextSnapshot s) @private => s.value.free(self.allocator);

fn void clear_snapshots(TextField* self, List{TextSnapshot}* list) @private {
	foreach (s : *list) free_snapshot(self, s);
	list.clear();
}

fn sz previous_char(String s, sz at) @private {
	if (at == 0) return 0;
	at--;
	while (at > 0 && conv::is_cont(s[at])) at--;
	return at;
}

fn sz next_char(String s, sz at) @private {
	if (at >= s.len) return s.len;
	at++;
	while (at < s.len && conv::is_cont(s[at])) at++;
	return at;
}

// A letter, a digit or any character past ASCII, such as kana and kanji: what words are made of.
fn bool is_word_byte(char c) @private => c >= 0x80 || c.is_alnum() || c == '_';

// The start of the word before `at`, past the spaces and punctuation before it.
fn sz previous_word(String s, sz at) @private {
	while (at > 0 && !is_word_byte(s[at - 1])) at = previous_char(s, at);
	while (at > 0 && is_word_byte(s[at - 1])) at = previous_char(s, at);
	return at;
}

// The end of the word after `at`, past the spaces and punctuation before it.
fn sz next_word(String s, sz at) @private {
	while (at < s.len && !is_word_byte(s[at])) at = next_char(s, at);
	while (at < s.len && is_word_byte(s[at])) at = next_char(s, at);
	return at;
}

<*
 Press to place the caret, drag or shift-press to select, press twice to select a word and three times to select
 everything.
*>
fn void TextField.use_pointer(&self, Cx* cx, PointerEvent event) {
	if (event.kind != POINTER_MOVE && event.button != qbui::LEFT_BUTTON) return cx.skip_render();
	if (event.kind != POINTER_MOVE) self.dragging = event.kind == POINTER_DOWN && event.clicks < 3;
	if (self.composition.len()) return;
	String s = self.text();
	sz at = self.offset_at(cx, event.x);
	switch {
		case event.kind == POINTER_MOVE:
			if (!self.dragging) return cx.skip_render();
			if (!self.drag_words) {
				self.caret = at;
			} else {
				sz[2] w = word_at(s, at);
				foreach (&o : self.drag_origin) {
					*o = math::min(*o, s.len); // the text may have shrunk
					while (*o > 0 && *o < s.len && conv::is_cont(s[*o])) (*o)--; // to a character's start
				}
				bool back = w[0] < self.drag_origin[0];
				self.anchor = back ? self.drag_origin[1] : self.drag_origin[0];
				self.caret = back ? w[0] : math::max(w[1], self.drag_origin[1]);
			}
		case event.kind != POINTER_DOWN: return;
		case event.clicks >= 3:
			self.anchor = 0;
			self.caret = s.len;
		case event.clicks == 2:
			self.drag_origin = word_at(s, at);
			self.anchor = self.drag_origin[0];
			self.caret = self.drag_origin[1];
		case event.mods.shift: self.caret = at;
		default: self.caret = self.anchor = at;
	}
	if (event.kind == POINTER_DOWN) self.drag_words = event.clicks == 2;
	self.typing = false;
	self.caret_hidden = false;
}

// The word byte `at` is in, or the one it ends, as [start, end); empty at `at` between words.
fn sz[2] word_at(String s, sz at) @private {
	sz start = at < s.len && is_word_byte(s[at]) ? next_char(s, at) : at;
	sz from = start > 0 && is_word_byte(s[start - 1]) ? previous_word(s, start) : at;
	return { from, from < at || start > at ? next_word(s, from) : at };
}

<*
 The byte offset of the character boundary nearest to `x`, in logical pixels from the field's left edge; the text
 starts after the padding, as `render` lays it out.
*>
fn sz TextField.offset_at(&self, Cx* cx, float x) {
	App* app = cx.app;
	if (!app.fonts.loaded) return self.caret;
	String s = self.text();
	x += self.offset - self.text_left;
	@pool() {
		return app.layout_text(s, float::inf, { .font_size = cx.theme().font_size.md }).offset_at(x, 0);
	};
}

const float FIELD_BORDER @private = 1;

fn void TextField.render(&self, Cx* cx) {
	Theme* theme = cx.theme();
	if (self.look_of) self.look = self.look_of(theme);
	bool focused = cx.has_focus();
	if (focused && !(ulong)self.blink) self.blink = cx.send_every(CARET_BLINK, TextFieldMsg.BLINK);
	if (!focused && (ulong)self.blink) {
		cx.cancel_timer(self.blink);
		self.blink = (TimerId)0;
		self.caret_hidden = false;
		self.composition.clear(); // the input method let go of it with the focus
	}

	// The text is one element, shaped whole, so kerning and glyph positions never change with the selection; the
	// selection and the caret lie over it as overlays, placed by the widths of that shaping.
	String s = self.text();
	@pool() {
		sz[2] sel = self.selection();
		sz caret = self.caret;
		bool composing = self.composition.len() > 0;
		if (composing) {
			// it replaces the selection once committed
			s = s[:sel[0]].tconcat(self.composition.str_view()).tconcat(s[sel[1]..]);
			sel = { sel[0], sel[0] + self.composition.len() };
			caret = sel[1];
		}
		float[] x = cx.fonts().loaded ? cx.fonts().get(0)
			.prefix_widths(s, theme.font_size.md) : mem::temp_array(float, s.len + 1);
		follow_caret(self, x[caret], x[s.len]);

		Color text = look_color(self.look.text, theme.text);
		Style field = {
			.h = theme.font_size.md * 2,
			.px = theme.space,
			.bg = theme.surface,
			.border = FIELD_BORDER, // one width whether focused or not
			.border_color = theme.border,
			.focused = { .border_color = theme.primary },
			.rounded = theme.radius.md,
		};
		if (self.look.own_box) field = self.look.box;
		field.flex = ROW;
		field.align = CENTER;
		if (!field.w) field.w = self.width;
		field.font_size = theme.font_size.md; // the widths of the caret positions are measured at it, in the main font
		field.font = { };
		self.text_left = field.layout().padding.left;
		field.cursor = TEXT;
		field.focusable = true;
		cx.@div(
			field,
			cx.on_key_down(&TextField.press_key),
			cx.on_text(&TextField.type_text),
			cx.on_pointer_down(&TextField.use_pointer),
			cx.on_pointer_move(&TextField.use_pointer),
			cx.on_pointer_up(&TextField.use_pointer)
		) {
			// the text scrolls sideways to keep the caret in view, in a box that cuts it to the field
			cx.@div({ .grow = 1, .h = theme.font_size.md * 1.6f, .clip = true, .measure = &self.view }) {
				cx.@div({ .flex = ROW, .align = CENTER, .h = theme.font_size.md * 1.6f, .x = -self.offset }) {
					if (composing) {
						// underlined as input methods show it: thin under all of it, thick under the part being converted
						underline(cx, x, sel[0], sel[1], 1, text);
						sz[2] t = self.composition_target;
						if (t[1] > t[0]) underline(cx, x, sel[0] + t[0], sel[0] + t[1], 2, text);
					} else if (sel[1] > sel[0]) {
						Style box = {
							.w = x[sel[1]] - x[sel[0]],
							.h = theme.font_size.md * 1.4f,
							.bg = look_color(self.look.selection, theme.selection),
							.overlay = true
						};
						box.mx = x[sel[0]]; // from the start of the text; an overlay's right margin takes no room
						cx.@div(box) {
						};
					}
					Color color = focused && !self.caret_hidden ? look_color(self.look.caret, text) : { 0, 0, 0, 0 };
					// the element text input and input method candidates are placed by
					Style bar = {
						.w = 1,
						.h = theme.font_size.md * 1.2f,
						.bg = color,
						.text_caret = true,
						.overlay = true
					};
					bar.mx = x[caret];
					cx.@div(bar) {
					};
					if (s.len) {
						cx.text(s, { .nowrap = true, .color = text });
					} else if (self.placeholder.len) {
						cx.text(
							self.placeholder,
							{ .nowrap = true, .color = look_color(self.look.muted, theme.muted) }
						);
					}
				};
			};
		};
	};
}

// Scroll the text so the caret, `at` from its start, shows in the view; text `width` wide never scrolls past its end.
fn void follow_caret(TextField* self, float at, float width) @private {
	float view = self.view.w;
	if (view <= 0) return; // not laid out yet
	if (at - self.offset > view - 2) self.offset = at - view + 2; // room for the caret's width
	if (at < self.offset) self.offset = at;
	self.offset = math::clamp(self.offset, 0f, math::max(0f, width + 2 - view));
}

// A line `thickness` high under bytes [from, to) of the field's text, at the bottom of a selection's box.
fn void underline(Cx* cx, float[] x, sz from, sz to, float thickness, Color color) @private {
	float size = cx.theme().font_size.md;
	Style box = { .w = x[to] - x[from], .h = size * 1.4f, .flex = COLUMN, .justify = END, .overlay = true };
	box.mx = x[from];
	cx.@div(box) {
		cx.@div({ .h = thickness, .bg = color }) {
		};
	};
}
