// The macOS title bar: transparent, with the content under it, and the traffic lights where the app wants them.
module cubeui_sdl3::cocoa @feat(DARWIN);

<* AppKit's NSWindowStyleMaskFullSizeContentView: the content view extends under the title bar. *>
const ulong STYLE_FULL_SIZE_CONTENT_VIEW = 1 << 15;

<* AppKit's NSWindowTitleHidden. *>
const long TITLE_HIDDEN = 1;

extern fn void* sel_register_name(ZString name) @cname("sel_registerName");
extern fn void objc_msg_send() @cname("objc_msgSend"); // called through the typed pointers below

alias SendBool = fn void(void* obj, void* sel, bool arg);
alias SendLong = fn void(void* obj, void* sel, long arg);
alias SendULong = fn void(void* obj, void* sel, ulong arg);
alias GetULong = fn ulong(void* obj, void* sel);
alias GetPtr = fn void*(void* obj, void* sel);
alias GetPtrLong = fn void*(void* obj, void* sel, long arg);
// shortcut: arm64 returns NSRect in registers; Intel needs objc_msgSend_stret
alias GetRect = fn NSRect(void* obj, void* sel);
alias SendPoint = fn void(void* obj, void* sel, NSPoint arg);
alias SendRect = fn void(void* obj, void* sel, NSRect arg);

struct NSPoint {
	double x, y;
}

struct NSRect {
	double x, y, w, h;
}

<* Make the title bar of `window`, an NSWindow, transparent with its title hidden, and put the content under it. *>
fn void transparent_titlebar(void* window) {
	((SendBool)&objc_msg_send)(window, sel_register_name("setTitlebarAppearsTransparent:"), true);
	((SendLong)&objc_msg_send)(window, sel_register_name("setTitleVisibility:"), TITLE_HIDDEN);
	ulong mask = ((GetULong)&objc_msg_send)(window, sel_register_name("styleMask"));
	((SendULong)&objc_msg_send)(window, sel_register_name("setStyleMask:"), mask | STYLE_FULL_SIZE_CONTENT_VIEW);
}

<*
 Put the close button's top-left at (x, y) from the window's top-left, keeping AppKit's spacing between
 the buttons. AppKit lays the buttons out again after showing and resizing the window, so this runs after
 every draw. The title bar container is resized to 2 * y + the button height so the buttons are not clipped.
*>
fn void place_traffic_lights(void* window, double x, double y) {
	void*[3] buttons;
	for (long i = 0; i < 3; i++) {
		buttons[i] = ((GetPtrLong)&objc_msg_send)(window, sel_register_name("standardWindowButton:"), i);
		if (!buttons[i]) return;
	}

	GetRect frame = (GetRect)&objc_msg_send;
	void* frame_sel = sel_register_name("frame");
	void* superview = sel_register_name("superview");
	NSRect close = frame(buttons[0], frame_sel);
	double spacing = frame(buttons[1], frame_sel).x - close.x;
	void* bar = ((GetPtr)&objc_msg_send)(buttons[0], superview); // NSTitlebarView
	void* container = ((GetPtr)&objc_msg_send)(bar, superview); // NSTitlebarContainerView
	void* theme = ((GetPtr)&objc_msg_send)(container, superview); // the window's frame view
	if (!bar || !container || !theme) return;

	NSRect window_frame = frame(theme, frame_sel);
	double height = 2 * y + close.h;
	// AppKit's y axis points up: the container sits at the top of the frame view, the buttons at its top
	((SendRect)&objc_msg_send)(
		container,
		sel_register_name("setFrame:"),
		(NSRect) { 0, window_frame.h - height, window_frame.w, height }
	);
	foreach (i, button : buttons) {
		((SendPoint)&objc_msg_send)(
			button,
			sel_register_name("setFrameOrigin:"),
			(NSPoint) { x + i * spacing, height - y - close.h }
		);
	}
}
