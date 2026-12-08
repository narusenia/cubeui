// Key bindings: chords such as "primary+c" mapped to the actions of an app or a widget.
module qbui;

// c3fmt off: c3fmt 0.3.4 does not know `excuse` and indents it
<* A chord string names an unknown key or modifier. *>
excuse BAD_CHORD;
// c3fmt on

<* A key with the modifiers that must be held, such as Cmd+Shift+Z. *>
struct Chord {
	Key key;
	Modifiers mods;
}

<*
 Read a chord such as "cmd+shift+z": modifiers (`shift`, `ctrl`, `alt` or `option`, `cmd`, and `primary` for Cmd
 on macOS and Ctrl elsewhere), then one key: a character, or `enter`, `tab`, `escape`, `space`, `backspace`,
 `delete`, `insert`, `home`, `end`, `pageup`, `pagedown`, `left`, `right`, `up`, `down`, `f1` to `f12`. Case does
 not matter ("Cmd+Shift+Z"); letters match the lowercase key events report. BAD_CHORD for anything else.
*>
fn Chord? chord(String text) => @pool() {
	Chord c;
	String rest = text.to_lower_tcopy();
	while (try plus = rest.index_of("+")) {
		if (plus == 0) break; // "+" itself, or a chord ending in "++"
		switch (rest[:plus]) {
			case "shift": c.mods.shift = true;
			case "ctrl": c.mods.ctrl = true;
			case "alt":
			case "option": c.mods.alt = true;
			case "cmd": c.mods.cmd = true;
			case "primary":
				$if env::DARWIN:
					c.mods.cmd = true;
				$else
					c.mods.ctrl = true;
				$endif
			default: return BAD_CHORD~;
		}
		rest = rest[plus + 1..];
	}
	c.key = key_named(rest)!;
	return c;
}

fn Key? key_named(String name) @private {
	if (name.len == 1 && name[0] > ' ' && name[0] < 127) return (Key)name[0];
	switch (name) {
		case "enter": return ENTER;
		case "tab": return TAB;
		case "escape": return ESCAPE;
		case "space": return SPACE;
		case "backspace": return BACKSPACE;
		case "delete": return DELETE;
		case "insert": return INSERT;
		case "home": return HOME;
		case "end": return END;
		case "pageup": return PAGE_UP;
		case "pagedown": return PAGE_DOWN;
		case "left": return LEFT;
		case "right": return RIGHT;
		case "up": return UP;
		case "down": return DOWN;
	}
	if (name.len >= 2 && name.len <= 3 && name[0] == 'f') {
		int n = name[1..].to_int() ?? 0;
		if (n >= 1 && n <= 12) return (Key)((uint)Key.F1 + (uint)n - 1);
	}
	return BAD_CHORD~;
}

<* Whether `event` is a press (or repeat) of this chord, with exactly its modifiers held. *>
fn bool Chord.matches(&self, KeyEvent event) {
	Modifiers m = event.mods;
	Modifiers want = self.mods;
	return event.down && event.key == self.key && m.shift == want.shift && m.ctrl == want.ctrl && m.alt == want.alt
		&& m.cmd == want.cmd;
}

<* Whether two chords name the same key with the same modifiers. *>
fn bool Chord.equals(self, Chord other) @operator(==) {
	Modifiers a = self.mods;
	Modifiers b = other.mods;
	return self.key == other.key && a.shift == b.shift && a.ctrl == b.ctrl && a.alt == b.alt && a.cmd == b.cmd;
}

module qbui::keymap <Action>;
import qbui, std::collections::list;

<* A chord and the action it stands for. *>
struct Binding {
	Chord chord;
	Action action;
}

<*
 Bindings from chords to actions of type `Action` (usually an enum), such as `Keymap{EditAction}`. When two
 bindings share a chord the later one wins, so an app can bind over the defaults of a widget.
*>
struct Keymap {
	List{Binding} bindings;
}

<* Set up an empty keymap whose bindings use `allocator`; free it with `free`. *>
fn Keymap* Keymap.init(&self, Allocator allocator) {
	self.bindings.init(allocator);
	return self;
}

<* Free the bindings. *>
fn void Keymap.free(&self) => self.bindings.free();

<* Bind `chord` (see `qbui::chord`) to `action`. BAD_CHORD when it cannot be read. *>
fn void? Keymap.bind(&self, String chord, Action action) {
	self.bindings.push({ qbui::chord(chord)!, action });
}

<* Remove every binding of `chord`, such as a default the user unbinds. *>
fn void Keymap.unbind(&self, Chord chord) {
	for (sz i = self.bindings.len(); i > 0; i--) {
		if (self.bindings[i - 1].chord == chord) self.bindings.remove_at(i - 1);
	}
}

<* Remove the bindings of `chord` to `action`, leaving its other bindings. *>
fn void Keymap.unbind_action(&self, Chord chord, Action action) @if(types::is_equatable_type(Action)) {
	for (sz i = self.bindings.len(); i > 0; i--) {
		Binding b = self.bindings[i - 1];
		if (b.chord == chord && b.action == action) self.bindings.remove_at(i - 1);
	}
}

<* Remove every binding, to bind the keymap again from scratch. *>
fn void Keymap.clear(&self) => self.bindings.clear();

<* The action bound to the chord `event` presses, or NOT_FOUND. *>
fn Action? Keymap.lookup(&self, KeyEvent event) {
	for (sz i = self.bindings.len(); i > 0; i--) {
		if (self.bindings[i - 1].chord.matches(event)) return self.bindings[i - 1].action;
	}
	return NOT_FOUND~;
}
