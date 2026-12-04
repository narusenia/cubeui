// A one-line text field: an entity that edits its text with the keyboard, the clipboard and input methods.
module cubeui;
import cubeui::entity, cubeui::keymap, std::time;

<* What a key press does in a text field; its keymap binds chords to these. *>
enum TextAction {
	LEFT,
	RIGHT,
	HOME,
	END,
	SELECT_LEFT,
	SELECT_RIGHT,
	SELECT_HOME,
	SELECT_END,
	SELECT_ALL,
	BACKSPACE,
	DELETE,
	COPY,
	CUT,
	PASTE,
}

<* Messages a text field sends itself. *>
enum TextFieldMsg {
	BLINK,
}

<* How often the caret blinks on or off. *>
const Duration CARET_BLINK = 530 * time::MS;

<*
 A one-line text field. Make one with `text_field`, create it as an entity, place it with `cx.view(handle)` and
 read what was typed with `content`. It takes the focus when pressed or reached with Tab; its keymap can be bound
 over (`field.keymap.bind("ctrl+h", BACKSPACE)`).
*>
struct TextField {
	Allocator allocator;
	DString value;
	sz caret; // byte offset in value, on a character boundary
	sz anchor; // the other end of the selection; equal to caret when nothing is selected
	DString composition; // an input method's text not yet committed, shown at the caret
	keymap::Keymap{TextAction} keymap;
	String placeholder; // shown while the field is empty
	TimerId blink; // 0 while the field has no focus
	bool caret_hidden; // the off half of a blink
}

<* A text field holding `text`, with its default keymap; its memory comes from `allocator`. *>
fn TextField text_field(Allocator allocator, String text = "", String placeholder = "") {
	TextField f = { .allocator = allocator, .placeholder = placeholder.copy(allocator) };
	f.value.init(allocator);
	f.value.append(text);
	f.caret = f.anchor = text.len;
	f.composition.init(allocator);
	f.keymap.init(allocator);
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
	{ "backspace", BACKSPACE },
	{ "delete", DELETE },
	{ "primary+c", COPY },
	{ "primary+x", CUT },
	{ "primary+v", PASTE },
};

<* Free the text, the composition and the keymap. *>
fn void TextField.free(&self) {
	self.value.free();
	self.composition.free();
	self.keymap.free();
	self.placeholder.free(self.allocator);
}

<* The text in the field; valid until it changes. *>
fn String TextField.content(&self) => self.value.str_view();

<* The selected bytes, as [start, end). *>
fn sz[2] TextField.selection(
	&self
) => self.caret < self.anchor ? { self.caret, self.anchor } : { self.anchor, self.caret };

fn void TextField.key(&self, Cx* cx, KeyEvent event) {
	if (self.composition.len()) return; // the input method has the keys
	TextAction? action = self.keymap.lookup(event);
	if (catch action) return;
	self.act(cx, action);
	self.caret_hidden = false;
	cx.notify();
}

fn void TextField.text(&self, Cx* cx, TextEvent event) {
	self.composition.clear();
	if (event.composing) {
		self.composition.append(event.text);
	} else {
		self.replace_selection(event.text);
	}
	self.caret_hidden = false;
	cx.notify();
}

fn void TextField.update(&self, Cx* cx, TextFieldMsg msg) {
	self.caret_hidden = !self.caret_hidden;
	cx.notify();
}

<* Do `action` to the text, the caret or the clipboard. *>
fn void TextField.act(&self, Cx* cx, TextAction action) {
	String s = self.content();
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
		case BACKSPACE:
			if (sel[0] == sel[1]) self.anchor = previous_char(s, self.caret);
			self.replace_selection("");
		case DELETE:
			if (sel[0] == sel[1]) self.anchor = next_char(s, self.caret);
			self.replace_selection("");
		case COPY: if (sel[0] != sel[1]) cx.copy(s[sel[0]:sel[1] - sel[0]]);
		case CUT:
			if (sel[0] == sel[1]) break;
			cx.copy(s[sel[0]:sel[1] - sel[0]]);
			self.replace_selection("");
		case PASTE:
			@pool() {
				// one line: a pasted line break ends the text
				String pasted = cx.paste(tmem);
				sz end = pasted.index_of_char('\n') ?? pasted.len;
				self.replace_selection(pasted[:end].trim_right("\r"));
			};
	}
}

<* Put `text` in place of the selection, with the caret after it. *>
fn void TextField.replace_selection(&self, String text) {
	sz[2] sel = self.selection();
	@pool() {
		String s = self.content();
		String rest = s[sel[1]..].tcopy();
		self.value.chop(sel[0]);
		self.value.append(text);
		self.value.append(rest);
	};
	self.caret = self.anchor = sel[0] + text.len;
}

fn sz previous_char(String s, sz at) @private {
	if (at == 0) return 0;
	at--;
	while (at > 0 && (s[at] & 0xC0) == 0x80) at--;
	return at;
}

fn sz next_char(String s, sz at) @private {
	if (at >= s.len) return s.len;
	at++;
	while (at < s.len && (s[at] & 0xC0) == 0x80) at++;
	return at;
}

fn void TextField.render(&self, Cx* cx) {
	Theme* theme = cx.theme();
	bool focused = cx.has_focus();
	entity::Handle{TextField} me = entity::current(cx);
	if (focused && !(ulong)self.blink) self.blink = me.send_every(cx, CARET_BLINK, TextFieldMsg.BLINK);
	if (!focused && (ulong)self.blink) {
		cx.cancel_timer(self.blink);
		self.blink = (TimerId)0;
		self.caret_hidden = false;
	}

	String s = self.content();
	sz[2] sel = self.selection();
	Style plain = { .nowrap = true };
	cx.@div(
		{
			.flex = ROW,
			.align = CENTER,
			.h = theme.font_size * 2,
			.px = theme.space,
			.bg = theme.surface,
			.border = focused ? 2 : 1,
			.border_color = focused ? theme.primary : theme.border,
			.rounded = theme.radius / 2,
			.cursor = TEXT,
			.focusable = true,
		}
	) {
		cx.text(s[:sel[0]], plain);
		if (self.caret == sel[0]) self.render_caret(cx, focused);
		if (sel[1] > sel[0]) {
			Color highlight = theme.primary;
			highlight.a = 64;
			cx.@div({ .bg = highlight }) {
				cx.text(s[sel[0]:sel[1] - sel[0]], plain);
			};
		}
		if (self.caret == sel[1] && sel[1] > sel[0]) self.render_caret(cx, focused);
		cx.text(s[sel[1]..], plain);
		if (!s.len && !self.composition.len() && self.placeholder.len) cx.text(
			self.placeholder,
			{ .nowrap = true, .color = theme.muted }
		);
	};
}

<* The caret, with the composition before it: the element text input and input method candidates are placed by. *>
fn void TextField.render_caret(&self, Cx* cx, bool focused) {
	Theme* theme = cx.theme();
	if (self.composition.len()) {
		cx.@div({ .border = 0, .bg = { theme.primary.r, theme.primary.g, theme.primary.b, 32 } }) {
			cx.text(self.composition.str_view(), { .nowrap = true });
		};
	}
	Color color = focused && !self.caret_hidden ? theme.text : { 0, 0, 0, 0 };
	cx.@div({ .w = 1, .h = theme.font_size * 1.2f, .bg = color, .text_caret = true }) {
	};
}
