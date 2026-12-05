// macOS key codes and modifier flags in cubeui's terms.
module cubeui_macos;
import cubeui;

// NSEventModifierFlags bits.
const ulong FLAG_SHIFT @private = 1 << 17;
const ulong FLAG_CONTROL @private = 1 << 18;
const ulong FLAG_OPTION @private = 1 << 19;
<* NSEventModifierFlagCommand. *>
const ulong FLAG_COMMAND = 1 << 20;

<* The key a macOS virtual key code names when it types no character, such as arrows and function keys; 0 for others. *>
fn Key special_key(ushort code) {
	switch (code) {
		case 0x24:  // return
		case 0x4C: // keypad enter
			return ENTER;
		case 0x30: return TAB;
		case 0x31: return SPACE;
		case 0x33: return BACKSPACE;
		case 0x35: return ESCAPE;
		case 0x75: return DELETE;
		case 0x72: return INSERT;  // help, where PC keyboards have insert
		case 0x73: return HOME;
		case 0x77: return END;
		case 0x74: return PAGE_UP;
		case 0x79: return PAGE_DOWN;
		case 0x7B: return LEFT;
		case 0x7C: return RIGHT;
		case 0x7D: return DOWN;
		case 0x7E: return UP;
		case 0x7A: return F1;
		case 0x78: return F2;
		case 0x63: return F3;
		case 0x76: return F4;
		case 0x60: return F5;
		case 0x61: return F6;
		case 0x62: return F7;
		case 0x64: return F8;
		case 0x65: return F9;
		case 0x6D: return F10;
		case 0x67: return F11;
		case 0x6F: return F12;
		default: return (Key)0;
	}
}

<*
 The key of a key event: its special key, else `character`, what the key types without modifiers, with letters made
 lowercase.
*>
fn Key key_for(ushort code, uint character) {
	Key special = special_key(code);
	if (special) return special;
	if (character >= 'A' && character <= 'Z') return (Key)(character + 32);
	return (Key)character;
}

<* The modifiers in NSEventModifierFlags `flags`. *>
fn Modifiers modifiers(
	ulong flags
) => {
	.shift = (flags & FLAG_SHIFT) != 0,
	.ctrl = (flags & FLAG_CONTROL) != 0,
	.alt = (flags & FLAG_OPTION) != 0,
	.cmd = (flags & FLAG_COMMAND) != 0,
};
