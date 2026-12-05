# Input

Most apps need only element handlers (`cx.on_click` and its siblings, see [Elements](elements.md#event-handlers)). This page covers the rest: keys, focus, raw pointer events, scrolling, cursors and the clipboard.

## Keyboard

An entity with a `key` method gets key events while it has the focus. When no entity with a `key` method has the focus, the window's root view gets them.

```c3
fn void Editor.key(&self, Cx* cx, KeyEvent event) {
	if (!event.down) return;
	if (event.key == Key.ESCAPE) self.close();
	if (event.key == 's' && event.mods.cmd) self.save();
	cx.notify(); // key methods are not handlers: say when the view changed
}
```

```c3
struct KeyEvent {
	Key key;        // the character for printable keys (letters lowercase), else a Key constant
	Modifiers mods; // shift, ctrl, alt, cmd (Command on macOS)
	bool down;      // false for a release
	bool repeat;    // sent again while the key is held
}
```

Other keys are `Key` constants: `ENTER`, `ESCAPE`, `BACKSPACE`, `TAB`, `SPACE`, `DELETE`, `INSERT`, `HOME`, `END`, `PAGE_UP`, `PAGE_DOWN`, `LEFT`, `RIGHT`, `UP`, `DOWN`, and `F1` to `F12`. Compare printable keys with a character: `event.key == 's'`.

Tab and Shift+Tab move the focus while the window has focusable elements, and then do not reach `key` methods.

## Typed text

An entity with a `text` method gets typed text, and the compositions of input methods (Japanese, Chinese), while it has the focus and shows an element with `.text_caret = true`. Text fields do this for you; write a `text` method only for an editor of your own.

```c3
struct TextEvent {
	String text;          // lives until the end of the frame
	bool composing;       // an input method's composition, shown in place of earlier ones; empty when it ends
	int selection_start;  // composing: byte offset of the part the input method selected; -1 = none
	int selection_length;
}
```

## Key bindings

A `Keymap` maps chords such as `"cmd+shift+z"` to actions of your own type:

```c3
enum EditorAction {
	SAVE,
	FIND,
}

Keymap{EditorAction} keys;
keys.init(mem);
keys.bind("primary+s", SAVE)!!;   // Cmd+S on macOS, Ctrl+S elsewhere
keys.bind("primary+f", FIND)!!;

// in the key method
if (try action = self.keys.lookup(event)) {
	switch (action) { ... }
}
```

- A chord is modifiers, then one key, joined with `+`, case ignored. Modifiers: `shift`, `ctrl`, `alt` (or `option`), `cmd`, and `primary` (Cmd on macOS, Ctrl elsewhere). Keys: a character, or `enter`, `tab`, `escape`, `space`, `backspace`, `delete`, `insert`, `home`, `end`, `pageup`, `pagedown`, `left`, `right`, `up`, `down`, `f1` to `f12`.
- `bind` fails with `BAD_CHORD` for a chord it cannot read. A chord matches only with exactly its modifiers held.
- When two bindings share a chord, the later one wins, so an app can bind over a widget's defaults. `cubeui::chord("cmd+z")` reads a single chord, and `chord.matches(event)` tests it.
- Free the keymap with `keys.free()`, for example in the entity's `free` method.

### Text field keys

A text field's keymap (`field.keymap`) binds these by default; bind over them to change one:

| Chord | Action |
|---|---|
| Left, Right, Home, End | Move the caret |
| Cmd+Left, Cmd+Right | To the start or end of the line |
| Alt+Left, Alt+Right (Ctrl on Linux and Windows) | By a word |
| Shift + any of the above | Select |
| Primary+A | Select all |
| Backspace, Delete | Delete a character or the selection |
| Alt+Backspace, Ctrl+Backspace | Delete a word |
| Primary+C, Primary+X, Primary+V | Copy, cut, paste |
| Primary+Z, Primary+Shift+Z | Undo, redo (up to 100 edits) |

## Focus

The focused entity gets key and text events.

- Pressing an element with `.focusable = true` gives the focus to the entity that rendered it; pressing elsewhere takes it away.
- Tab moves the focus to the next focusable element in tree order, Shift+Tab to the previous one, wrapping around.
- From code: `cx.focus(handle)`, `cx.blur()`, and `cx.has_focus()` (does the entity being rendered have it?). Gaining or losing the focus renders the entity again, so `render` can draw a focus ring.

## Raw pointer events

For drags, drawing or sliders, give the entity a `pointer` method. When the pointer is pressed on one of its elements (the nearest entity with a `pointer` method from the element up), it gets the press, then every move and the release, also outside its elements, until the button goes up.

```c3
fn void Slider.pointer(&self, Cx* cx, PointerEvent event) {
	if (event.kind == POINTER_UP) return;
	self.value = math::clamp(event.x / WIDTH, 0f, 1f);
	cx.notify();
}
```

```c3
struct PointerEvent {
	EventKind kind;  // POINTER_DOWN, POINTER_MOVE or POINTER_UP
	float x, y;      // from the top-left corner of the entity's outermost element
	uint button;     // LEFT_BUTTON (1), 2 for the middle button, RIGHT_BUTTON (3)
	uint clicks;     // on POINTER_DOWN: 2 for a double click, 3 for a triple click
	Modifiers mods;
}
```

Element handlers (`on_click`) and a `pointer` method can be used together.

## Scrolling

Scroll regions (see [Styles](style.md#scrolling)) scroll with:

- the wheel and the trackpad: the innermost region under the pointer that can still move that way,
- dragging a scroll bar thumb,
- the keyboard, when no focused entity takes the key: arrows by 40 px (`SCROLL_LINE`), Page Up, Page Down and Space (Shift+Space back) by a page, Home and End to the ends. The keys move the innermost region under the pointer that can move, else the first in the window.

## Cursors

`.cursor` sets the pointer's shape over an element and its children: `POINTER` (a hand, for buttons and links), `TEXT`, `WAIT`, `CROSSHAIR`, `PROGRESS`, `MOVE`, `NOT_ALLOWED`, and the resize arrows `EW_RESIZE`, `NS_RESIZE`, `NWSE_RESIZE`, `NESW_RESIZE`. `DEFAULT` takes the parent's.

## Clipboard

```c3
cx.copy("some text");
String s = cx.paste(tmem); // empty when the clipboard holds no text
```

Outside a window (in tests) the App keeps a clipboard of its own.
