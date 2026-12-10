# Input

Most apps need only element handlers (`cx.on_click` and its siblings, see [Elements](elements.md#event-handlers)). This page covers the rest: keys, focus, raw pointer events, scrolling, cursors and the clipboard.

## Keyboard

Keys go to handlers on elements: from the focused element up to the root, or from the root element when nothing has the focus.

```c3
cx.@div(EDITOR, cx.on_key("primary+s", &Editor.save), cx.on_key("escape", &Editor.close), cx.on_key_down(&Editor.press)) {
	...
};

fn void Editor.press(&self, Cx* cx, KeyEvent event) {
	if (event.key != 'j' || !event.mods.ctrl) return cx.propagate(); // not ours: the next handler up gets it
	self.join_lines();
}
```

| Macro | When it runs |
|---|---|
| `cx.on_key(chord, ...)` | The chord is pressed (and repeated while held). Takes the three forms of `on_click`; an element takes any number |
| `cx.key_sends(chord, on)` | As `on_key`, sending the message of `on`, a handler from `on_click` or the like: a component given one handler answers both the pointer and the keyboard |
| `cx.on_key_down(method[, arg])` | A key goes down; the method gets the `KeyEvent` |
| `cx.on_key_up(method[, arg])` | A key goes up |

- At each element, its matching `on_key` chords come first, then its `on_key_down` or `on_key_up`.
- The first handler takes the key. To pass it on to the next handler up the tree, call `cx.propagate()` (and `cx.skip_render()` when nothing changed).
- A key no handler takes, or that the last one passes on, scrolls the window (see [Scrolling](#scrolling)).

```c3
struct KeyEvent {
	Key key;        // the character for printable keys (letters lowercase), else a Key constant
	Modifiers mods; // shift, ctrl, alt, cmd (Command on macOS)
	bool down;      // false for a release
	bool repeat;    // sent again while the key is held
}
```

Other keys are `Key` constants: `ENTER`, `ESCAPE`, `BACKSPACE`, `TAB`, `SPACE`, `DELETE`, `INSERT`, `HOME`, `END`, `PAGE_UP`, `PAGE_DOWN`, `LEFT`, `RIGHT`, `UP`, `DOWN`, and `F1` to `F12`. Compare printable keys with a character: `event.key == 's'`.

Tab and Shift+Tab move the focus while the window has focusable elements, and then do not reach key handlers. A focused element with `.takes_tab = true`, such as the editor, gets them instead, and Ctrl+Tab and Ctrl+Shift+Tab move the focus from it.

## Typed text

`cx.on_text(method[, arg])` gets typed text, and the compositions of input methods (Japanese, Chinese), as a `TextEvent`, from the focused element up, like keys. Text input is on while the focused element's entity shows an element with `.text_caret = true`. Text fields do this for you; use `on_text` only for an editor of your own.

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
enum AppAction {
	SAVE,
	FIND,
}

Keymap{AppAction} keys;
keys.init(mem);
keys.bind("primary+s", SAVE)!!;   // Cmd+S on macOS, Ctrl+S elsewhere
keys.bind("primary+f", FIND)!!;

// in an on_key_down method
if (try action = self.keys.lookup(event)) {
	switch (action) { ... }
}
```

- A chord is modifiers, then one key, joined with `+`, case ignored. Modifiers: `shift`, `ctrl`, `alt` (or `option`), `cmd`, and `primary` (Cmd on macOS, Ctrl elsewhere). Keys: a character, or `enter`, `tab`, `escape`, `space`, `backspace`, `delete`, `insert`, `home`, `end`, `pageup`, `pagedown`, `left`, `right`, `up`, `down`, `f1` to `f12`.
- `bind` fails with `BAD_CHORD` for a chord it cannot read. A chord matches only with exactly its modifiers held.
- When two bindings share a chord, the later one wins, so an app can bind over a widget's defaults. `qbui::chord("cmd+z")` reads a single chord, and `chord.matches(event)` tests it.
- `keys.unbind(chord)` removes every binding of a chord (a `Chord` from `qbui::chord`), `keys.unbind_action(chord, action)` only its binding to that action, and `keys.clear()` all of them, to bind again from scratch. Chords compare with `==`.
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

One element has the focus; key and text events start there.

- Pressing an element with `.focusable = true`, with the left or middle button, gives it the focus; pressing elsewhere takes it away. A right press leaves the focus where it is.
- Tab moves the focus to the next focusable element in tree order, Shift+Tab to the previous one, wrapping around. Two fields of one entity are two stops.
- From code: `cx.focus(handle)` (the entity's first focusable element), `cx.focus_self()` (the same for the entity being rendered or updated, such as when a text field it opened closes), `cx.blur()`, and `cx.has_focus()` (is the focused element one of the entity being rendered?). Gaining or losing the focus renders the entity again, so `render` can draw a focus ring.
- Of another entity: `cx.focused(handle)`, `app.focused(handle)` or `handle.focused(ctx)` tell whether one of its elements has the focus in any window; `handle.focus(ctx)` and `app.focus(handle)` give it the focus, as `cx.focus` does. Apps need not read the window's focus fields.
- The focus stays with its entity when the elements above the focused one change, such as a sibling panel of a dock that hides, or a split that turns: when the focused element is not found again, the entity's first focusable element takes the focus.
- `cx.on_focus(...)` and `cx.on_blur(...)` on an element run when it or an element inside it takes or loses the focus; they take the three forms of `on_click`.

## Raw pointer events

For drags, drawing or sliders, give an element pointer handlers. Each takes a method of the rendering entity that gets a `PointerEvent`, after the method's own argument if it has one:

```c3
cx.box(TRACK, cx.on_pointer(&Slider.drag));

fn void Slider.drag(&self, Cx* cx, PointerEvent event) {
	if (event.kind == POINTER_DOWN) self.dragging = true;
	if (self.dragging) self.value = math::clamp(event.x / WIDTH, 0f, 1f);
	if (event.kind == POINTER_UP) self.dragging = false;
}
```

| Macro | When it runs |
|---|---|
| `cx.on_pointer_down(method[, arg])` | A button goes down on the element |
| `cx.on_pointer_move(method[, arg])` | The pointer moves over the element, or anywhere while a press on it lasts |
| `cx.on_pointer_up(method[, arg])` | A button goes up over the element, or anywhere after a press on it |
| `cx.on_pointer(method[, arg])` | All three, with one method that tells them apart by `event.kind`: the usual handler of a drag |

- The element a button goes down on (the innermost one under the pointer with any pointer handler) gets the moves and the release that follow, also outside it, until that button goes up.
- Without a press, a move goes to the innermost element under the pointer that has `on_pointer_move`.
- `x` and `y` are measured from the element's top-left corner.
- A pointer handler that calls `cx.propagate()` passes the event to the next element up with a handler of its kind, measured from that element's corner. Content inside a pan and zoom view passes on the presses and moves it does not use, so that a middle drag pans.
- With a handle first, the method is another entity's, as with `on_click`: `cx.on_pointer_down(self.dock, &Dock.drag, i)`. Every handler that gets an event (`on_hover`, the pointer, scroll, key and text handlers, `on_drop`) takes this form, so a component's macro can lay out elements in the app's render that its own entity answers.

```c3
struct PointerEvent {
	EventKind kind;  // POINTER_DOWN, POINTER_MOVE or POINTER_UP
	float x, y;      // from the element's top-left corner
	uint button;     // LEFT_BUTTON (1), MIDDLE_BUTTON (2), RIGHT_BUTTON (3)
	uint clicks;     // on POINTER_DOWN: 2 for a double click, 3 for a triple click
	Modifiers mods;
	float dx, dy;    // how far the pointer moved since the last pointer event
}
```

Pointer handlers and `on_click` can be on the same element.

A drag that changes a value, such as a scrubber's or a knob's, can call `cx.capture_pointer()` while its button is held: the pointer hides and stays still, and the moves that follow report only `dx` and `dy`, so the drag goes on past the edge of the screen. When the button goes up the pointer shows again where the drag was captured. Such a drag reads `dx` and `dy`, not `x` and `y`. Without a window, as in tests, the call does nothing and `dx` and `dy` come from the positions.

## Hovering

`cx.on_hover(method[, arg])` runs the method with `true` when the pointer moves onto the element or one of its children, and with `false` when it leaves them: `fn void Row.hovered(&self, Cx* cx, int row, bool over)`. For colors alone, `.hover` in the style is enough (see [Styles](style.md#hover-and-pressed)).

## The wheel

`cx.on_scroll(method[, arg])` gets the wheel over the element as a `ScrollEvent` (`dx`, `dy` in logical pixels, positive toward the end; `x`, `y` from the element's corner). The innermost element under the pointer with a handler takes it, and scroll regions around it do not move.

## Drag and drop

`cx.drag(value)` among an element's handlers makes it draggable, carrying a copy of `value`. `cx.on_drop(method[, arg])` takes dropped values of the type of the method's last parameter:

```c3
struct CardId { int index; }

cx.@div(CARD, cx.drag((CardId) { i })) { cx.text(card.title); };
cx.@div(LANE, cx.on_drop(&Board.move, column)) { ... };

fn void Board.move(&self, Cx* cx, int column, CardId card) => self.cards[card.index].column = column;
```

- A drag starts when the pointer moves 4 px (`DRAG_THRESHOLD`) with the left button down on the element; a press that hardly moves stays a click.
- While dragging, a translucent copy of the element follows the pointer, and the element under it whose `on_drop` takes the value's type shows its `.drop_over` colors. Near the edge of a scroll region (`DRAG_SCROLL_EDGE`, 24 logical pixels) the drag scrolls it, faster closer to the edge. Escape cancels the drag.
- On the release, the innermost element under the pointer that takes the type gets the value; elsewhere the drag ends with nothing.
- `cx.drop_target()`, right after an element is placed, tells whether the moving drag would drop on it; the views render again when that changes, so a target can show what a drop there does beyond itself, such as the half of a group a docked tab would take.
- `cx.dragging(CardId)` tells a render whether a drag carrying that type is moving; the views render again when a drag starts and ends, so drop targets can be shown only while it lasts, and take no presses otherwise.
- The value is copied byte for byte when the press starts; pointers inside it must stay valid until the drop. Give a small struct type of its own, so targets take only what they expect.

Files dragged in from Finder drop as `Paths` (`paths`, a `String[]` valid during the handler) on the innermost element under the drop whose method takes `Paths`: `fn void Board.drop_files(&self, Cx* cx, Paths dropped)`.

## Scrolling

Scroll regions (see [Styles](style.md#scrolling)) scroll with:

- the wheel and the trackpad: the innermost region under the pointer that can still move that way, unless an element under the pointer has `on_scroll`,
- dragging a scroll bar thumb (drawn darker under the pointer), or pressing its track beside the thumb, which pages toward the press and, held, pages again until the thumb reaches the pointer,
- the keyboard, when no key handler takes the key: arrows by 40 px (`SCROLL_LINE`), Page Up, Page Down and Space (Shift+Space back) by a page, Home and End to the ends. The keys move the innermost region under the pointer that can move, else the first in the window.

## Cursors

`.cursor` sets the pointer's shape over an element and its children: `POINTER` (a hand, for buttons and links), `TEXT`, `WAIT`, `CROSSHAIR`, `PROGRESS`, `MOVE`, `NOT_ALLOWED`, and the resize arrows `EW_RESIZE`, `NS_RESIZE`, `NWSE_RESIZE`, `NESW_RESIZE`. `DEFAULT` takes the parent's.

## Clipboard

```c3
cx.copy("some text");
String s = cx.paste(tmem); // empty when the clipboard holds no text
```

Outside a window (in tests) the App keeps a clipboard of its own.
