module qbui;
import text;

<* What an Event reports. *>
enum EventKind {
	NONE,
	QUIT, // the whole application is asked to end
	CLOSE, // the user asked to close the window
	RESIZE,
	REDRAW,
	POINTER_MOVE,
	POINTER_DOWN,
	POINTER_UP,
	SCROLL,
	KEY_DOWN,
	KEY_UP,
	TEXT, // text was typed: a character, or what an input method committed
	COMPOSE, // an input method's composition changed; empty text ends it
	APPEARANCE, // the system switched between light and dark; `Platform.dark` tells which
	FILE_DROP, // a file was dropped on the window: `text` is its path, `x`, `y` where; more may follow
	FILE_DROP_END, // the files dropped since the last FILE_DROP_END are complete
	MENU, // an item of a native menu was chosen: `menu` is its id
}

<* Platform events in qbui's own types; backends translate theirs into these. *>
struct Event {
	EventKind kind;
	ulong window; // `Surface.id` of the window it happened in; 0 = the App's current window
	float x, y; // pointer position, in logical pixels
	float dx, dy; // SCROLL: how far to scroll, in logical pixels; positive moves toward the end (right, down);
	// POINTER_MOVE while the pointer is relative: how far it moved, as x and y stay where the drag started
	uint button; // pointer button: 1 left, 2 middle, 3 right
	uint clicks; // POINTER_DOWN, POINTER_UP: 2 for the second click of a double click
	Key key;
	Modifiers mods; // KEY_DOWN, KEY_UP, POINTER_DOWN, POINTER_UP
	bool repeat; // KEY_DOWN: sent again while the key is held
	String text; // TEXT, COMPOSE: UTF-8, valid until the next call of next_event
	int selection_start; // COMPOSE: byte offset of the selected part of the composition; -1 = none
	int selection_length; // COMPOSE: its length in bytes
	ulong menu; // MENU: the id of the chosen item, as `Menus.id_of` gives it
}

<*
 A key, as the character it types for printable keys (letters as lowercase ASCII) and as one of these constants
 for the others. The values follow SDL's keycodes.
*>
constset Key : inline uint {
	BACKSPACE = 8,
	TAB = 9,
	ENTER = 13,
	ESCAPE = 27,
	SPACE = 32,
	DELETE = 127,
	F1 = 0x4000003A,
	F2,
	F3,
	F4,
	F5,
	F6,
	F7,
	F8,
	F9,
	F10,
	F11,
	F12,
	INSERT = 0x40000049,
	HOME,
	PAGE_UP,
	END = 0x4000004D,
	PAGE_DOWN,
	RIGHT,
	LEFT,
	DOWN,
	UP,
}

<* Modifier keys held during a key event; left and right are not told apart. *>
struct Modifiers {
	bool shift, ctrl, alt;
	bool cmd; // Command on macOS, the Windows key elsewhere
}

<* A key going down or up, as the entity's `key` method gets it. *>
struct KeyEvent {
	Key key;
	Modifiers mods;
	bool down;
	bool repeat; // sent again while the key is held
}

<*
 A press, move or release of the pointer, as the entity's `pointer` method gets it. The entity under a press gets
 the moves and the release that follow, also outside it, until the button goes up.
*>
struct PointerEvent {
	EventKind kind; // POINTER_DOWN, POINTER_MOVE or POINTER_UP
	float x, y; // from the top-left corner of the entity's outermost element, in logical pixels
	uint button;
	uint clicks; // POINTER_DOWN: 2 for the second click of a double click, 3 for a triple click
	Modifiers mods;
	float dx, dy; // how far the pointer moved since the last pointer event, also while `cx.capture_pointer` hides it
}

<* Typed or composed text, as the entity's `text` method gets it. `text` lives until the end of the frame. *>
struct TextEvent {
	String text;
	bool composing; // an input method's composition, shown in place of earlier ones; empty when it ends
	int selection_start; // composing: byte offset in `text` of the part the input method has selected; -1 = none
	int selection_length;
}

<* The pointer's shape over an element. *>
enum Cursor {
	DEFAULT, // the arrow; in a style: the parent's cursor
	TEXT, // an I-beam
	WAIT,
	CROSSHAIR,
	PROGRESS,
	NWSE_RESIZE,
	NESW_RESIZE,
	EW_RESIZE,
	NS_RESIZE,
	MOVE,
	NOT_ALLOWED,
	POINTER, // a pointing hand, for links and buttons
}

<* How the window's title bar looks. *>
enum Titlebar {
	STANDARD, // the system's title bar
	TRANSPARENT, // macOS: content extends under a transparent title bar; the traffic lights stay
	NONE, // no frame at all; use `.drag` elements to move the window
}

<* How to open a window, as a struct literal: `{ .title = "app", .width = 640, .titlebar = TRANSPARENT }`. *>
struct WindowOptions {
	String title;
	int width, height; // logical pixels; 0 = 800 x 600
	int min_width, min_height; // 0 = no minimum
	bool fixed_size; // the user cannot resize the window
	bool transparent; // what the app leaves transparent shows the desktop
	bool always_on_top;
	Titlebar titlebar;
	// macOS with a TRANSPARENT title bar: top-left of the close button from the window's top-left;
	// 0 = where AppKit puts them
	float[<2>] traffic_lights;
}

<* What a point of the window does for the window manager. *>
enum WindowArea {
	NORMAL,
	DRAG,
	RESIZE_TOP_LEFT,
	RESIZE_TOP,
	RESIZE_TOP_RIGHT,
	RESIZE_RIGHT,
	RESIZE_BOTTOM_RIGHT,
	RESIZE_BOTTOM,
	RESIZE_BOTTOM_LEFT,
	RESIZE_LEFT,
}

<* Logical pixels along the edges of a resizable frameless window that resize it where the backend draws no frame. *>
const float RESIZE_BORDER = 6;

<*
 The resize area at (x, y) in a window of `size` logical pixels: within RESIZE_BORDER of an edge, corners first;
 NORMAL elsewhere, outside the window too (a drag that left it). For backends whose frameless windows have no edges
 from the OS (X11, Win32).
*>
fn WindowArea edge_area(float[<2>] size, float x, float y) {
	if (x < 0 || y < 0 || x >= size.x || y >= size.y) return NORMAL;
	bool left = x < RESIZE_BORDER;
	bool right = x >= size.x - RESIZE_BORDER;
	if (y < RESIZE_BORDER) return left ? RESIZE_TOP_LEFT : right ? RESIZE_TOP_RIGHT : RESIZE_TOP;
	if (y >= size.y - RESIZE_BORDER) return left ? RESIZE_BOTTOM_LEFT : right ? RESIZE_BOTTOM_RIGHT : RESIZE_BOTTOM;
	return left ? RESIZE_LEFT : right ? RESIZE_RIGHT : NORMAL;
}

<* Answers what the window point (x, y), in logical pixels, does. *>
alias WindowAreaFn = fn WindowArea(void* data, float x, float y);
<* Renders and draws a frame at once. *>
alias RedrawFn = fn void(void* data);

<* What the App needs from a platform layer for the whole application. Backends live outside qbui. *>
interface Platform {
	<*
	 Take the next event of any window. `wait_ms`: 0 returns at once, below 0 blocks until an event arrives, else
	 blocks at most that many milliseconds. False when there is none.
	*>
	fn bool next_event(Event* event, long wait_ms);
	<* Open a window as `options` says; fails, after logging why, when the platform refuses. *>
	fn Surface? open_window(WindowOptions options);
	<* Put `text` on the system clipboard. *>
	fn void set_clipboard(String text);
	<* The text on the system clipboard, copied into `allocator`; empty when there is none. *>
	fn String clipboard(Allocator allocator);
	<* Make a waiting `next_event` return; called from other threads, such as when a background task finishes. *>
	fn void wake();
	<* Whether the system shows dark windows (dark mode); false when it cannot tell. *>
	fn bool dark();
	<*
	 Show `menus` as the application's menu bar, with the chords of their items; choosing an item sends a MENU event
	 with
	 the item's id (`App.menus.id_of`). The items live until the next call. NONE when the platform has no menu bar.
	*>
	fn MenuSupport set_menu_bar(MenuItem[] menus);
	<* Release the platform; its windows are closed before. *>
	fn void close();
}

<* What the App needs from one window of a platform layer and its renderer. *>
interface Surface {
	<* The id that events of this window carry in `Event.window`; never 0. *>
	fn ulong id();
	<* The size of the window in logical pixels. *>
	fn float[<2>] size();
	<* Physical pixels per logical pixel. *>
	fn float scale();
	<*
	 Draw `quads`; glyph quads sample `glyphs`, image quads `images`, custom shader quads use their place in `shaders`
	 (compiled on first use), and external texture quads sample `external_textures` directly on the GPU.
	*>
	fn void draw(
		Color clear,
		Quad[] quads,
		text::Atlas* glyphs,
		Images* images,
		ShaderSource[] shaders,
		ExternalTexture[] external_textures
	);
	<* Ask `area` what the point under the pointer does, such as dragging the window. *>
	fn void set_window_area(WindowAreaFn area, void* data);
	<* Show `cursor` while the pointer is over the window. *>
	fn void set_cursor(Cursor cursor);
	<*
	 While `on`, hide the pointer and keep it where it is, and send POINTER_MOVE events with how far it moved in `dx`
	 and `dy`, so a drag goes on past the edge of the screen; when it ends the pointer shows again where it was.
	*>
	fn void set_relative_pointer(bool on);
	<*
	 Open `items` as a context menu at `x`, `y` in logical pixels; choosing one sends a MENU event as the menu bar does.
	 False when the platform has no context menus, so the kit draws it.
	*>
	fn bool show_menu(MenuItem[] items, float x, float y);
	<*
	 Ask `redraw` for a frame when the OS needs one at once, such as during a live resize, while `next_event` waits.
	*>
	fn void set_redraw(RedrawFn redraw, void* data);
	<*
	 Receive text input (TEXT and COMPOSE events) while `on`, with the input method's candidates placed by `caret`
	 (logical pixels: x, y, w, h).
	*>
	fn void set_text_input(bool on, float[4] caret);
	<* Show `title` in the window's title bar; the window keeps a copy. *>
	fn void set_title(String title);
	<*
	 Show that the window holds unsaved changes, as the OS does: a dot in the close button on macOS, `*` before the
	 title elsewhere.
	*>
	fn void set_edited(bool edited);
	<*
	 Show the system's dialog for `dialog` over the window until it closes: the chosen paths, the array and each path in
	 `allocator`; empty when cancelled or where there is none.
	*>
	fn String[] choose_files(FileDialog dialog, Allocator allocator);
	<* Minimize the window to the Dock or the taskbar. *>
	fn void minimize();
	<* Maximize the window (zoom it on macOS), or restore it when it is. *>
	fn void toggle_maximized();
	<* Close the window. *>
	fn void close();
}
