// Keys and text input on X11: key symbols in qbui's terms, and the XIM input method, whose composition the app draws
// itself (on-the-spot) where the input method allows it.
module qbui_linux;
import qbui, std::collections::list, std::math, qbui_linux::x11, qbui_linux::logging;

<* The key of key event `e`: what the key types without modifiers, with letters lowercase, or a special key. *>
fn Key key_of(x11::XKeyEvent* e) => key_for(x11::lookup_keysym(e, 0));

<* The key that key symbol `sym` names; 0 for keys qbui does not know. *>
fn Key key_for(KeySym sym) {
	switch (sym) {
		case 0xFF08: return BACKSPACE;
		case 0xFF09:
		case 0xFE20: // ISO_Left_Tab, Shift+Tab
			return TAB;
		case 0xFF0D:
		case 0xFF8D: // KP_Enter
			return ENTER;
		case 0xFF1B: return ESCAPE;
		case 0xFFFF: return DELETE;
		case 0xFF63: return INSERT;
		case 0xFF50: return HOME;
		case 0xFF57: return END;
		case 0xFF55: return PAGE_UP;
		case 0xFF56: return PAGE_DOWN;
		case 0xFF51: return LEFT;
		case 0xFF52: return UP;
		case 0xFF53: return RIGHT;
		case 0xFF54: return DOWN;
		case 0xFFBE..0xFFC9: return (Key)(Key.F1 + (uint)(sym - 0xFFBE));
	}
	if (sym >= 'A' && sym <= 'Z') return (Key)(sym + 32);
	// Latin-1 symbols are their code points; others carry the code point above 0x01000000
	if ((sym >= 0x20 && sym <= 0x7E) || (sym >= 0xA0 && sym <= 0xFF)) return (Key)sym;
	if (sym >= 0x01000100 && sym <= 0x0110FFFF) return (Key)(sym - 0x01000000);
	return (Key)0;
}

<* The modifiers in an X event's `state`; Super is cmd. *>
fn Modifiers modifiers(
	uint state
) => {
	.shift = (state & x11::SHIFT_MASK) != 0,
	.ctrl = (state & x11::CONTROL_MASK) != 0,
	.alt = (state & x11::MOD1_MASK) != 0,
	.cmd = (state & x11::MOD4_MASK) != 0,
};

// Open the input method that XMODIFIERS names, else Xlib's built-in one (dead keys and Compose); none when the
// locale is not supported.
fn void open_input_method(Xlib* self) @private {
	if (!setlocale(LC_CTYPE, "") || !x11::supports_locale()) setlocale(LC_CTYPE, "C.UTF-8");
	if (!x11::supports_locale()) {
		logging::warn("X does not support the locale; text input is limited to what keys type");
		return;
	}
	x11::set_locale_modifiers("");
	self.im = x11::open_im(self.display, null, null, null);
	if (!self.im) {
		x11::set_locale_modifiers("@im=none");
		self.im = x11::open_im(self.display, null, null, null);
	}
	if (!self.im) {
		logging::warn("no input method opened");
		return;
	}

	XimStyles* styles;
	if (x11::get_im_values(self.im, x11::XN_QUERY_INPUT_STYLE, &styles, null) || !styles) {
		self.im_style = x11::XIM_PREEDIT_NOTHING | x11::XIM_STATUS_NOTHING;
		return;
	}
	defer x11::free(styles);
	XimStyle on_the_spot = x11::XIM_PREEDIT_CALLBACKS | x11::XIM_STATUS_NOTHING;
	self.im_style = x11::XIM_PREEDIT_NOTHING | x11::XIM_STATUS_NOTHING;
	for (int i = 0; i < styles.count_styles; i++) {
		if (styles.supported_styles[i] == on_the_spot) self.im_style = on_the_spot;
	}
	logging::info(
		"input method opened, composition %s",
		self.im_style == on_the_spot ? "drawn by qbui" : "drawn by the input method"
	);
}

// The window's input context, with callbacks that queue the composition when the app draws it; none without an
// input method.
fn void create_input_context(XlibWindow* self) @private {
	Xlib* p = self.platform;
	if (!p.im) return;
	if (p.im_style & x11::XIM_PREEDIT_CALLBACKS) {
		XimCallback start = { self, &preedit_start };
		XimCallback done = { self, &preedit_done };
		XimCallback draw = { self, &preedit_draw };
		XimCallback caret = { self, &preedit_caret };
		void* attributes = x11::va_create_nested_list(
			0,
			x11::XN_PREEDIT_START_CALLBACK,
			&start,
			x11::XN_PREEDIT_DONE_CALLBACK,
			&done,
			x11::XN_PREEDIT_DRAW_CALLBACK,
			&draw,
			x11::XN_PREEDIT_CARET_CALLBACK,
			&caret,
			null
		);
		self.ic = x11::create_ic(
			p.im,
			x11::XN_INPUT_STYLE,
			p.im_style,
			x11::XN_CLIENT_WINDOW,
			self.window,
			x11::XN_FOCUS_WINDOW,
			self.window,
			x11::XN_PREEDIT_ATTRIBUTES,
			attributes,
			null
		);
		x11::free(attributes);
	} else {
		self.ic = x11::create_ic(
			p.im,
			x11::XN_INPUT_STYLE,
			p.im_style,
			x11::XN_CLIENT_WINDOW,
			self.window,
			x11::XN_FOCUS_WINDOW,
			self.window,
			null
		);
	}
	if (!self.ic) {
		logging::warn("no input context for window \"%s\"; text input is off", self.options.title);
		return;
	}
	x11::unset_ic_focus(self.ic);
}

<* Receive TEXT and COMPOSE events while `on`, with the input method's candidates placed by `caret`. *>
fn void XlibWindow.set_text_input(&self, bool on, float[4] caret) @dynamic {
	self.caret = caret;
	bool was = self.text_input;
	self.text_input = on;
	if (!self.ic) return;
	if (!on) {
		if (was) end_composition(self);
		return;
	}
	if (!was && self.focused) x11::set_ic_focus(self.ic);
	place_candidates(self);
}

// Drop the composition the input method holds and tell the app it ended.
fn void end_composition(XlibWindow* self) @private {
	char* rest = x11::utf8_reset_ic(self.ic);
	if (rest) x11::free(rest);
	x11::unset_ic_focus(self.ic);
	if (self.composing) {
		self.composing = false;
		self.preedit.clear();
		self.feedback.clear();
		self.platform.push({ .kind = COMPOSE, .window = self.window_id, .selection_start = -1 });
	}
}

// Tell the input method where the caret is, below which it shows its candidates.
fn void place_candidates(XlibWindow* self) @private {
	float scale = self.platform.scale;
	XPoint spot = { (short)(self.caret[0] * scale), (short)((self.caret[1] + self.caret[3]) * scale) };
	void* attributes = x11::va_create_nested_list(0, x11::XN_SPOT_LOCATION, &spot, null);
	x11::set_ic_values(self.ic, x11::XN_PREEDIT_ATTRIBUTES, attributes, null);
	x11::free(attributes);
}

// Queue TEXT for what key press `e` types, as the input context commits it; control characters type nothing.
fn void type_text(XlibWindow* self, x11::XKeyEvent* e) @private {
	if (!self.ic) return;
	char[256] small;
	char* buffer = &small;
	int capacity = small.len;
	KeySym sym;
	int status;
	int length = x11::utf8_lookup_string(self.ic, e, buffer, capacity, &sym, &status);
	if (status == x11::LOOKUP_BUFFER_OVERFLOW) {
		capacity = length + 1;
		buffer = mem::alloc_array(char, capacity);
		length = x11::utf8_lookup_string(self.ic, e, buffer, capacity, &sym, &status);
	}
	defer if (buffer != &small) mem::free(buffer);
	if (status != x11::LOOKUP_CHARS && status != x11::LOOKUP_BOTH) return;
	String text = (String)buffer[:length];
	if (!text.len || text[0] < 0x20 || text[0] == 0x7F) return;

	Xlib* p = self.platform;
	if (self.composing) {
		self.composing = false;
		self.preedit.clear();
		self.feedback.clear();
		p.push({ .kind = COMPOSE, .window = self.window_id, .selection_start = -1 });
	}
	p.push({ .kind = TEXT, .window = self.window_id, .text = text });
}

fn CInt preedit_start(Xic ic, void* client, void* call) @private {
	XlibWindow* self = client;
	self.preedit.clear();
	self.feedback.clear();
	return -1; // no limit on the composition's length
}

fn void preedit_done(Xic ic, void* client, void* call) @private {
	XlibWindow* self = client;
	self.preedit.clear();
	self.feedback.clear();
	if (!self.composing) return;
	self.composing = false;
	self.platform.push({ .kind = COMPOSE, .window = self.window_id, .selection_start = -1 });
}

fn void preedit_caret(Xic ic, void* client, void* call) @private {
}

// Replace `chg_length` code points at `chg_first` of the composition with the input method's text, then queue it.
fn void preedit_draw(Xic ic, void* client, XimPreeditDrawCallbackStruct* call) @private {
	XlibWindow* self = client;
	sz first = math::clamp((sz)call.chg_first, 0, self.preedit.len());
	sz removed = math::clamp((sz)call.chg_length, 0, self.preedit.len() - first);
	for (sz i = 0; i < removed; i++) {
		self.preedit.remove_at(first);
		self.feedback.remove_at(first);
	}
	insert_text(self, first, call.text);
	queue_composition(self);
}

fn void insert_text(XlibWindow* self, sz at, XimText* text) @private {
	if (!text || !text.string) return;
	if (text.encoding_is_wchar) {
		uint* chars = text.string;
		for (sz i = 0; i < text.length; i++) {
			self.preedit.insert_at(at + i, chars[i]);
			self.feedback.insert_at(at + i, text.feedback ? text.feedback[i] : 0);
		}
		return;
	}
	// multibyte strings are UTF-8, as the locale is
	String utf8 = ((ZString)text.string).str_view();
	sz i;
	for (sz offset = 0; offset < utf8.len && i < text.length; i++) {
		sz length = utf8.len - offset;
		Char32? decoded = conv::utf8_to_char32(&utf8[offset], &length);
		Char32 c = '?';
		if (try decoded) {
			c = decoded;
		} else {
			length = 1; // a malformed byte becomes one '?' and the rest still decodes
		}
		offset += length;
		self.preedit.insert_at(at + i, c);
		self.feedback.insert_at(at + i, text.feedback ? text.feedback[i] : 0);
	}
}

// Queue COMPOSE with the composition as UTF-8, its first highlighted run as the selection; empty ends it.
fn void queue_composition(XlibWindow* self) @private {
	@pool() {
		DString out;
		out.tinit();
		int start = -1;
		int end = -1;
		foreach (i, c : self.preedit) {
			bool selected = (self.feedback[i] & (x11::XIM_REVERSE | x11::XIM_HIGHLIGHT)) != 0;
			if (selected && start < 0) {
				start = (int)out.len();
			} else if (!selected && start >= 0 && end < 0) {
				end = (int)out.len();
			}
			out.append_char32(c);
		}
		if (start >= 0 && end < 0) end = (int)out.len();
		self.composing = self.preedit.len() > 0;
		self.platform.push(
			{
				.kind = COMPOSE,
				.window = self.window_id,
				.text = out.str_view(),
				.selection_start = start,
				.selection_length = start < 0 ? 0 : end - start
			}
		);
	};
}
