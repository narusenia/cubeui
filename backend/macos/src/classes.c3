// The Objective-C classes the backend registers with the runtime: the window, its view (input, text input, drops),
// the window delegate and the application delegate. Their methods queue qbui events on the Platform.
module qbui_macos;
import qbui, std::os::darwin::objc, std::math;

// NSEventType values of the pointer events.
const ulong EVENT_LEFT_MOUSE_DOWN @private = 1;
const ulong EVENT_RIGHT_MOUSE_DOWN @private = 3;
const ulong EVENT_OTHER_MOUSE_DOWN @private = 25;

<* Register QbuiWindow, QbuiView, QbuiWindowDelegate and QbuiAppDelegate, once per process. *>
fn void register_classes() {
	if (objc::lookUpClass("QbuiView")) return;

	// a borderless window becomes key only when it says it can
	ObjClass window = objc::@class("NSWindow").new_subclass("QbuiWindow");
	window.add_method("canBecomeKeyWindow", &yes, "B@:");
	window.add_method("canBecomeMainWindow", &yes, "B@:");
	objc::register_new_subclass(window);

	register_view();

	ObjClass delegate = objc::nsobject().new_subclass("QbuiWindowDelegate");
	delegate.add_method("windowShouldClose:", &window_should_close, "B@:@");
	delegate.add_method("windowDidResize:", &window_did_resize, "v@:@");
	delegate.add_method("windowDidChangeBackingProperties:", &window_did_change_backing, "v@:@");
	objc::register_new_subclass(delegate);

	ObjClass app = objc::nsobject().new_subclass("QbuiAppDelegate");
	app.add_method("applicationShouldTerminate:", &should_terminate, "Q@:@");
	objc::register_new_subclass(app);
}

fn void register_view() @private {
	ObjClass view = objc::@class("NSView").new_subclass("QbuiView");
	view.add_ivar("qbui_window", void*, "^v");
	view.add_method("isFlipped", &yes, "B@:");
	view.add_method("acceptsFirstResponder", &yes, "B@:");
	view.add_method("acceptsFirstMouse:", &yes_with, "B@:@");
	view.add_method("mouseDown:", &pointer_down, "v@:@");
	view.add_method("rightMouseDown:", &pointer_down, "v@:@");
	view.add_method("otherMouseDown:", &pointer_down, "v@:@");
	view.add_method("mouseUp:", &pointer_up, "v@:@");
	view.add_method("rightMouseUp:", &pointer_up, "v@:@");
	view.add_method("otherMouseUp:", &pointer_up, "v@:@");
	view.add_method("mouseMoved:", &pointer_move, "v@:@");
	view.add_method("mouseDragged:", &pointer_move, "v@:@");
	view.add_method("rightMouseDragged:", &pointer_move, "v@:@");
	view.add_method("otherMouseDragged:", &pointer_move, "v@:@");
	view.add_method("scrollWheel:", &scroll_wheel, "v@:@");
	// keys come from the event stream (see `handle_key`); these only keep AppKit from beeping
	view.add_method("keyDown:", &ignore_key, "v@:@");
	view.add_method("keyUp:", &ignore_key, "v@:@");
	view.add_method("flagsChanged:", &flags_changed, "v@:@");
	view.add_method("resetCursorRects", &reset_cursor_rects, "v@:");
	view.add_method("viewDidChangeEffectiveAppearance", &appearance_changed, "v@:");
	view.add_method("draggingEntered:", &dragging_entered, "Q@:@");
	view.add_method("performDragOperation:", &perform_drag, "B@:@");

	class_add_protocol(view, objc_get_protocol("NSTextInputClient"));
	view.add_method("insertText:replacementRange:", &insert_text, "v@:@{_NSRange=QQ}");
	view.add_method(
		"setMarkedText:selectedRange:replacementRange:",
		&set_marked_text,
		"v@:@{_NSRange=QQ}{_NSRange=QQ}"
	);
	view.add_method("unmarkText", &unmark_text, "v@:");
	view.add_method("hasMarkedText", &has_marked_text, "B@:");
	view.add_method("markedRange", &marked_range, "{_NSRange=QQ}@:");
	view.add_method("selectedRange", &selected_range, "{_NSRange=QQ}@:");
	view.add_method("validAttributesForMarkedText", &valid_attributes, "@@:");
	view.add_method(
		"attributedSubstringForProposedRange:actualRange:",
		&attributed_substring,
		"@@:{_NSRange=QQ}^{_NSRange=QQ}"
	);
	view.add_method(
		"firstRectForCharacterRange:actualRange:",
		&first_rect,
		"{CGRect={CGPoint=dd}{CGSize=dd}}@:{_NSRange=QQ}^{_NSRange=QQ}"
	);
	view.add_method("characterIndexForPoint:", &character_index, "Q@:{CGPoint=dd}");
	view.add_method("doCommandBySelector:", &do_command, "v@::");
	objc::register_new_subclass(view);
}

fn bool yes(ObjId self, ObjSel cmd) @private => true;

fn bool yes_with(ObjId self, ObjSel cmd, ObjId arg) @private => true;

// Where `e` happened in the view, in logical pixels from its top-left corner.
fn NSPoint location(ObjId view, ObjId e) @private {
	return view.send(NSPoint, "convertPoint:fromView:", e.send(NSPoint, "locationInWindow"), (ObjId)null);
}

// qbui's button number: 1 left, 2 middle, 3 right, then on from 4.
fn uint button_of(ObjId e) @private {
	long number = e.send(long, "buttonNumber");
	switch (number) {
		case 1: return 3;
		case 2: return 2;
		default: return (uint)number + 1;
	}
}

fn void queue_pointer(ObjId view, ObjId e, EventKind kind) @private {
	MacWindow* w = window_of(view);
	if (!w) return;
	NSPoint at = location(view, e);
	uint button = kind == POINTER_MOVE ? 0 : button_of(e);
	if (kind == POINTER_DOWN && button == 1 && drag(w, at, e)) return;
	w.mac.push(
		{
			.kind = kind,
			.window = w.window_id,
			.x = (float)at.x,
			.y = (float)at.y,
			.button = button,
			.clicks = kind == POINTER_MOVE ? 0 : (uint)e.send(long, "clickCount"),
			.mods = modifiers(e.send(ulong, "modifierFlags"))
		}
	);
}

// Move the window when `area` says the press at `at` is on a DRAG area; true when it did.
fn bool drag(MacWindow* self, NSPoint at, ObjId e) @private {
	if (!self.area || self.area(self.area_data, (float)at.x, (float)at.y) != DRAG) return false;
	if (e.send(long, "clickCount") == 2) {
		// shortcut: a double click always zooms, read AppleActionOnDoubleClick when someone asks for minimize
		self.window.send_void("performZoom:", (ObjId)null);
	} else {
		self.window.send_void("performWindowDragWithEvent:", e);
	}
	return true;
}

fn void pointer_down(ObjId self, ObjSel cmd, ObjId e) @private => queue_pointer(self, e, POINTER_DOWN);

fn void pointer_up(ObjId self, ObjSel cmd, ObjId e) @private => queue_pointer(self, e, POINTER_UP);

fn void pointer_move(ObjId self, ObjSel cmd, ObjId e) @private => queue_pointer(self, e, POINTER_MOVE);

fn void scroll_wheel(ObjId self, ObjSel cmd, ObjId e) @private {
	MacWindow* w = window_of(self);
	if (!w) return;
	NSPoint at = location(self, e);
	// trackpads report points; wheels report lines
	float unit = e.send(bool, "hasPreciseScrollingDeltas") ? 1 : SCROLL_UNIT;
	w.mac.push(
		{
			.kind = SCROLL,
			.window = w.window_id,
			.x = (float)at.x,
			.y = (float)at.y,
			.dx = (float)-e.send(double, "scrollingDeltaX") * unit,
			.dy = (float)-e.send(double, "scrollingDeltaY") * unit
		}
	);
}

// The key of `e`: what it types without modifiers, so Option does not turn it into a dead key.
fn Key key_of(ObjId e) @private {
	ObjId characters = e.send(ObjId, "charactersByApplyingModifiers:", (ulong)0);
	uint character = characters && characters.send(
		ulong,
		"length"
	) ? characters.send(ushort, "characterAtIndex:", (ulong)0)
		: 0;
	return key_for(e.send(ushort, "keyCode"), character);
}

fn void ignore_key(ObjId self, ObjSel cmd, ObjId e) @private {
}

// Hand a modifier change to the input method while text input is on: Caps Lock set to switch input sources comes so.
fn void flags_changed(ObjId self, ObjSel cmd, ObjId e) @private {
	MacWindow* w = window_of(self);
	if (w && w.text_input) self.send(ObjId, "inputContext").send(bool, "handleEvent:", e);
}

<*
 Queue the key event `e` for the window it belongs to, and hand a key press to the input method while text input is
 on. Taken from the event stream, because AppKit sends no keyUp: while Command is held and keeps Command key presses
 for menus.
*>
fn void handle_key(ObjId e, bool down) {
	ObjId window = e.send(ObjId, "window");
	ObjId view = window ? window.send(ObjId, "contentView") : null;
	MacWindow* w = window_of(view);
	if (!w) return;
	if (!down) {
		w.mac.push(
			{
				.kind = KEY_UP,
				.window = w.window_id,
				.key = key_of(e),
				.mods = modifiers(e.send(ulong, "modifierFlags"))
			}
		);
		return;
	}
	w.mac.push(
		{
			.kind = KEY_DOWN,
			.window = w.window_id,
			.key = key_of(e),
			.mods = modifiers(e.send(ulong, "modifierFlags")),
			.repeat = e.send(bool, "isARepeat")
		}
	);
	// the input context calls back insertText: and setMarkedText: for what the key types
	if (w.text_input) {
		view.send_void("interpretKeyEvents:", objc::@class("NSArray").send(ObjId, "arrayWithObject:", e));
	}
}

fn void reset_cursor_rects(ObjId self, ObjSel cmd) @private {
	MacWindow* w = window_of(self);
	if (!w) return;
	self.send_void("addCursorRect:cursor:", self.send(NSRect, "bounds"), ns_cursor(w.cursor));
}

fn void appearance_changed(ObjId self, ObjSel cmd) @private {
	MacWindow* w = window_of(self);
	if (w) w.mac.push({ .kind = APPEARANCE });
}

fn ulong dragging_entered(ObjId self, ObjSel cmd, ObjId info) @private => DRAG_OPERATION_COPY;

fn bool perform_drag(ObjId self, ObjSel cmd, ObjId info) @private {
	MacWindow* w = window_of(self);
	if (!w) return false;
	NSPoint at = self.send(NSPoint, "convertPoint:fromView:", info.send(NSPoint, "draggingLocation"), (ObjId)null);
	ObjId classes = objc::@class("NSArray").send(ObjId, "arrayWithObject:", objc::@class("NSURL"));
	ObjId urls = info.send(ObjId, "draggingPasteboard")
		.send(ObjId, "readObjectsForClasses:options:", classes, (ObjId)null);
	ulong count = urls ? urls.send(ulong, "count") : 0;

	for (ulong i = 0; i < count; i++) {
		ObjId url = urls.send(ObjId, "objectAtIndex:", i);
		if (!url.send(bool, "isFileURL")) continue;
		w.mac.push(
			{
				.kind = FILE_DROP,
				.window = w.window_id,
				.x = (float)at.x,
				.y = (float)at.y,
				.text = utf8(url.send(ObjId, "path"))
			}
		);
	}
	w.mac.push({ .kind = FILE_DROP_END, .window = w.window_id, .x = (float)at.x, .y = (float)at.y });
	return true;
}

// The plain string of an NSString or NSAttributedString, as input methods pass either.
fn ObjId plain_string(ObjId text) @private {
	if (text.send(bool, "isKindOfClass:", objc::@class("NSAttributedString"))) return text.send(ObjId, "string");
	return text;
}

// UTF-8 bytes of the first `units` UTF-16 code units of `text`.
fn int utf8_length(ObjId text, ulong units) @private {
	ulong length = text.send(ulong, "length");
	ObjId prefix = text.send(ObjId, "substringToIndex:", math::min(units, length));
	return (int)prefix.send(ulong, "lengthOfBytesUsingEncoding:", UTF8_ENCODING);
}

fn void insert_text(ObjId self, ObjSel cmd, ObjId text, NSRange replacement) @private {
	MacWindow* w = window_of(self);
	if (!w) return;
	if (w.composing) {
		w.mac.push({ .kind = COMPOSE, .window = w.window_id, .selection_start = -1 });
		w.composing = false;
		w.marked_length = 0;
	}
	w.mac.push({ .kind = TEXT, .window = w.window_id, .text = utf8(plain_string(text)) });
}

fn void set_marked_text(ObjId self, ObjSel cmd, ObjId text, NSRange selected, NSRange replacement) @private {
	MacWindow* w = window_of(self);
	if (!w) return;
	ObjId plain = plain_string(text);
	w.marked_length = plain.send(ulong, "length");
	w.composing = w.marked_length > 0;
	if (!w.composing || selected.location == NOT_FOUND) {
		w.mac.push({ .kind = COMPOSE, .window = w.window_id, .text = utf8(plain), .selection_start = -1 });
		return;
	}
	ulong first = math::min(selected.location, w.marked_length);
	ulong last = math::min(selected.length, w.marked_length - first) + first;
	int start = utf8_length(plain, first);
	w.mac.push(
		{
			.kind = COMPOSE,
			.window = w.window_id,
			.text = utf8(plain),
			.selection_start = start,
			.selection_length = utf8_length(plain, last) - start
		}
	);
}

fn void unmark_text(ObjId self, ObjSel cmd) @private {
	MacWindow* w = window_of(self);
	if (!w || !w.composing) return;
	w.composing = false;
	w.marked_length = 0;
	w.mac.push({ .kind = COMPOSE, .window = w.window_id, .selection_start = -1 });
}

fn bool has_marked_text(ObjId self, ObjSel cmd) @private {
	MacWindow* w = window_of(self);
	return w && w.composing;
}

fn NSRange marked_range(ObjId self, ObjSel cmd) @private {
	MacWindow* w = window_of(self);
	if (!w || !w.composing) return { NOT_FOUND, 0 };
	return { 0, w.marked_length };
}

// qbui keeps the text, so the input method sees an empty document with the caret at its start.
fn NSRange selected_range(ObjId self, ObjSel cmd) @private => { 0, 0 };

fn ObjId valid_attributes(ObjId self, ObjSel cmd) @private => objc::@class("NSArray").send(ObjId, "array");

fn ObjId attributed_substring(ObjId self, ObjSel cmd, NSRange range, NSRange* actual) @private => null;

fn ulong character_index(ObjId self, ObjSel cmd, NSPoint at) @private => NOT_FOUND;

// Keys that type no text, such as arrows, already came as KEY_DOWN.
fn void do_command(ObjId self, ObjSel cmd, ObjSel command) @private {
}

// Where the input method puts its candidates: by the caret, in screen coordinates.
fn NSRect first_rect(ObjId self, ObjSel cmd, NSRange range, NSRange* actual) @private {
	MacWindow* w = window_of(self);
	if (!w) return { };
	NSRect caret = { w.caret[0], w.caret[1], math::max(w.caret[2], 1f), w.caret[3] };
	NSRect in_window = self.send(NSRect, "convertRect:toView:", caret, (ObjId)null);
	return w.window.send(NSRect, "convertRectToScreen:", in_window);
}

fn bool window_should_close(ObjId self, ObjSel cmd, ObjId window) @private {
	MacWindow* w = window_of(window.send(ObjId, "contentView"));
	if (w) w.mac.push({ .kind = CLOSE, .window = w.window_id });
	return false;
}

fn void window_did_resize(ObjId self, ObjSel cmd, ObjId notification) @private {
	ObjId window = notification.send(ObjId, "object");
	MacWindow* w = window_of(window.send(ObjId, "contentView"));
	if (!w) return;
	w.mac.push({ .kind = RESIZE, .window = w.window_id });
	// AppKit runs its own loop during a live resize, so the app's loop cannot draw the new size in time
	if (w.redraw && window.send(bool, "inLiveResize")) w.redraw(w.redraw_data);
}

fn void window_did_change_backing(ObjId self, ObjSel cmd, ObjId notification) @private {
	MacWindow* w = window_of(notification.send(ObjId, "object").send(ObjId, "contentView"));
	if (w) w.mac.push({ .kind = RESIZE, .window = w.window_id });
}
