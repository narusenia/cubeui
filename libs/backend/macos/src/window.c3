// qbui's Surface on AppKit: an NSWindow whose view draws through a CAMetalLayer and turns AppKit's events into
// qbui's.
module qbui_macos;
import qbui, text, std::os::darwin::objc, std::math, qbui_macos::logging;

<* Logical pixels per line of a mouse wheel without precise deltas. *>
const float SCROLL_UNIT = 10;

// AppKit's values used here, from the AppKit headers.
const ulong STYLE_BORDERLESS @private = 0;
const ulong STYLE_TITLED @private = 1 << 0;
const ulong STYLE_CLOSABLE @private = 1 << 1;
const ulong STYLE_MINIATURIZABLE @private = 1 << 2;
const ulong STYLE_RESIZABLE @private = 1 << 3;
const ulong STYLE_FULL_SIZE_CONTENT_VIEW @private = 1 << 15;
const ulong BACKING_BUFFERED @private = 2;
const long TITLE_HIDDEN @private = 1;
const long FLOATING_WINDOW_LEVEL @private = 3;
const ulong DRAG_OPERATION_COPY @private = 1;
const ZString PASTEBOARD_TYPE_FILE_URL @private = "public.file-url";

<* An NSWindow and its view, drawn by its platform's Renderer. *>
struct MacWindow (Surface) {
	Mac* mac;
	ObjId window; // QbuiWindow, owned
	ObjId view; // QbuiView, owned by the window
	ObjId layer; // CAMetalLayer, owned by the view
	WindowOptions options;
	ulong window_id;
	WindowAreaFn area;
	void* area_data;
	RedrawFn redraw;
	void* redraw_data;
	Cursor cursor;
	bool relative; // the pointer is hidden and held still; moves report deltas from `held`
	NSPoint held; // where the pointer went relative, in the view
	bool text_input;
	float[4] caret; // logical pixels: x, y, w, h
	bool composing;
	ulong marked_length; // UTF-16 code units of the composition
}

<*
 Open a window as `options` says, setting up the shared renderer with the first one. When Metal refuses, logs why
 and fails with METAL_FAILED.
*>
fn Surface? Mac.open_window(&self, WindowOptions options) @dynamic {
	void* pool = objc::pool_push();
	defer objc::pool_pop(pool);
	if (!self.renderer.device) {
		defer catch self.renderer.free();
		self.renderer.init(MTLPixelFormat.BGRA8_UNORM, self.external_device, self.external_queue)!;
	}

	MacWindow* w = alloc::new(self.allocator, MacWindow);
	w.mac = self;
	w.options = options;
	w.options.title = options.title.copy(self.allocator); // the caller's string may not outlive the window
	w.window_id = ++self.last_window_id;
	create(w);
	float[<2>] size = w.size();
	logging::info("opened window \"%s\" %.0fx%.0f at pixel density %.2f", options.title, size.x, size.y, w.scale());
	return w;
}

fn void create(MacWindow* self) @private {
	WindowOptions options = self.options;
	ulong style = options.titlebar == NONE ? STYLE_BORDERLESS : STYLE_TITLED | STYLE_CLOSABLE | STYLE_MINIATURIZABLE;
	if (!options.fixed_size) style |= STYLE_RESIZABLE;
	if (options.titlebar == TRANSPARENT) style |= STYLE_FULL_SIZE_CONTENT_VIEW;
	NSRect rect = { 0, 0, options.width ? options.width : 800, options.height ? options.height : 600 };

	self.window = objc::@class("QbuiWindow").alloc()
		.send(ObjId, "initWithContentRect:styleMask:backing:defer:", rect, style, BACKING_BUFFERED, false);
	ObjId window = self.window;
	window.send_void("setReleasedWhenClosed:", false);
	window.send_void("setTitle:", nsstring(options.title));
	if (options.titlebar == TRANSPARENT) {
		window.send_void("setTitlebarAppearsTransparent:", true);
		window.send_void("setTitleVisibility:", TITLE_HIDDEN);
	}
	if (options.titlebar == NONE) window.send_void("setHasShadow:", true);
	if (options.min_width || options.min_height) {
		window.send_void("setContentMinSize:", (NSSize) { options.min_width, options.min_height });
	}
	if (options.always_on_top) window.send_void("setLevel:", FLOATING_WINDOW_LEVEL);
	if (options.transparent) {
		window.send_void("setOpaque:", false);
		window.send_void("setBackgroundColor:", objc::@class("NSColor").send(ObjId, "clearColor"));
	}

	create_view(self, rect);
	window.send_void("setDelegate:", self.mac.window_delegate);
	window.send_void("setAcceptsMouseMovedEvents:", true);
	window.send(bool, "makeFirstResponder:", self.view);
	window.send_void("center");
	window.send_void("makeKeyAndOrderFront:", (ObjId)null);
}

// The content view, a layer-hosting view whose CAMetalLayer the renderer draws into.
fn void create_view(MacWindow* self, NSRect rect) @private {
	self.view = objc::@class("QbuiView").alloc().send(ObjId, "initWithFrame:", rect);
	self.view.set_ivar("qbui_window", self);

	self.layer = objc::@class("CAMetalLayer").send(ObjId, "layer");
	self.layer.send_void("setDevice:", self.mac.renderer.device);
	self.layer.send_void("setPixelFormat:", MTLPixelFormat.BGRA8_UNORM);
	self.layer.send_void("setFramebufferOnly:", true);
	self.layer.send_void("setContentsScale:", (double)self.scale());
	if (self.options.transparent) self.layer.send_void("setOpaque:", false);
	self.view.send_void("setLayer:", self.layer);
	self.view.send_void("setWantsLayer:", true);

	ObjId types = objc::@class("NSArray").send(ObjId, "arrayWithObject:", objc_string(PASTEBOARD_TYPE_FILE_URL));
	self.view.send_void("registerForDraggedTypes:", types);
	self.window.send_void("setContentView:", self.view);
	self.view.release(); // the window keeps it
}

<* Close and release the window. *>
fn void MacWindow.minimize(&self) @dynamic => self.window.send_void("miniaturize:", (ObjId)null);

fn void MacWindow.toggle_maximized(&self) @dynamic => self.window.send_void("zoom:", (ObjId)null);

fn void MacWindow.close(&self) @dynamic {
	void* pool = objc::pool_push();
	defer objc::pool_pop(pool);
	if (self.window) {
		// AppKit may still call the view while the window goes away
		self.view.set_ivar("qbui_window", null);
		self.window.send_void("setDelegate:", (ObjId)null);
		self.window.send_void("orderOut:", (ObjId)null);
		self.window.send_void("close");
		self.window.release();
		logging::info("closed window \"%s\"", self.options.title);
	}
	self.options.title.free(self.mac.allocator);
	alloc::free(self.mac.allocator, self);
}

<* The id that the window's events carry. *>
fn ulong MacWindow.id(&self) @dynamic => self.window_id;

<* The size of the content view in logical pixels. *>
fn float[<2>] MacWindow.size(&self) @dynamic {
	NSRect bounds = self.view.send(NSRect, "bounds");
	return { (float)bounds.w, (float)bounds.h };
}

<* Physical pixels per logical pixel. *>
fn float MacWindow.scale(&self) @dynamic => (float)self.window.send(double, "backingScaleFactor");

<* Ask `area`, with `data`, what a point under a press does; DRAG moves the window. *>
fn void MacWindow.set_window_area(&self, WindowAreaFn area, void* data) @dynamic {
	self.area = area;
	self.area_data = data;
}

<* Call `redraw` with `data` while the user resizes the window, when AppKit runs its own loop. *>
fn void MacWindow.set_redraw(&self, RedrawFn redraw, void* data) @dynamic {
	self.redraw = redraw;
	self.redraw_data = data;
}

<* Show `cursor` while the pointer is over the view. *>
fn void MacWindow.set_cursor(&self, Cursor cursor) @dynamic {
	if (cursor == self.cursor) return;
	void* pool = objc::pool_push();
	defer objc::pool_pop(pool);
	self.cursor = cursor;
	ns_cursor(cursor).send_void("set");
	self.window.send_void("invalidateCursorRectsForView:", self.view);
}

extern fn int cg_associate_mouse(bool connected) @cname("CGAssociateMouseAndMouseCursorPosition");

<* Hide the pointer and hold it still while `on`, so moves report only deltas; it shows again where it was held. *>
fn void MacWindow.set_relative_pointer(&self, bool on) @dynamic {
	if (on == self.relative) return;
	void* pool = objc::pool_push();
	defer objc::pool_pop(pool);
	self.relative = on;
	if (on) {
		NSPoint screen = objc::@class("NSEvent").send(NSPoint, "mouseLocation");
		NSPoint in_window = self.window.send(NSPoint, "convertPointFromScreen:", screen);
		self.held = self.view.send(NSPoint, "convertPoint:fromView:", in_window, (ObjId)null);
	}
	cg_associate_mouse(!on);
	if (on) {
		objc::@class("NSCursor").send_void("hide");
	} else {
		objc::@class("NSCursor").send_void("unhide");
	}
}

<* Receive TEXT and COMPOSE events while `on`, with the input method's candidates placed by `caret`. *>
fn void MacWindow.set_text_input(&self, bool on, float[4] caret) @dynamic {
	void* pool = objc::pool_push();
	defer objc::pool_pop(pool);
	ObjId context = self.view.send(ObjId, "inputContext");
	if (!on && self.composing) {
		context.send_void("discardMarkedText");
		self.composing = false;
	}
	self.text_input = on;
	self.caret = caret;
	if (on) context.send_void("invalidateCharacterCoordinates");
}

<*
 Clear the window to `clear`, draw `quads` and present the frame; glyph quads sample `glyphs`, image quads `images`,
 custom shader quads use `shaders`.
 Skips the frame, with a warning, when the layer gives no drawable.
*>
fn void MacWindow.draw(
	&self,
	Color clear,
	Quad[] quads,
	text::Atlas* glyphs,
	Images* images,
	ShaderSource[] shaders,
	ExternalTexture[] external_textures
) @dynamic {
	void* pool = objc::pool_push();
	defer objc::pool_pop(pool);
	float scale = self.scale();
	float[<2>] size = self.size();
	self.layer.send_void("setContentsScale:", (double)scale);
	self.layer.send_void("setDrawableSize:", (NSSize) { (double)(size.x * scale), (double)(size.y * scale) });
	// during a live resize the frame is shown in the transaction that resizes the window, so it does not lag behind;
	// set before taking the drawable, which follows the mode it was taken in
	bool live = self.window.send(bool, "inLiveResize");
	self.layer.send_void("setPresentsWithTransaction:", live);
	ObjId drawable = self.layer.send(ObjId, "nextDrawable");
	if (!drawable) {
		logging::warn("no drawable for window \"%s\"; the frame is skipped", self.options.title);
		return;
	}

	Renderer* renderer = &self.mac.renderer;
	ObjId cmd = renderer.queue.send(ObjId, "commandBuffer");
	if (!cmd) {
		logging::warn("no command buffer for window \"%s\"; the frame is skipped", self.options.title);
		return;
	}
	renderer.encode(
		cmd,
		drawable.send(ObjId, "texture"),
		clear,
		quads,
		size,
		scale,
		glyphs,
		images,
		shaders,
		external_textures
	);
	if (live) {
		cmd.send_void("commit");
		cmd.send_void("waitUntilScheduled");
		drawable.send_void("present");
	} else {
		cmd.send_void("presentDrawable:", drawable);
		cmd.send_void("commit");
	}
	self.mac.drawn = true;

	WindowOptions* options = &self.options;
	if (options.titlebar == TRANSPARENT && (options.traffic_lights.x || options.traffic_lights.y)) {
		place_traffic_lights(self.window, options.traffic_lights.x, options.traffic_lights.y);
	}
}

<*
 Put the close button's top-left at (x, y) from the window's top-left, keeping AppKit's spacing between the buttons.
 AppKit lays the buttons out again after showing and resizing the window, so this runs after every draw. The title
 bar container is resized to 2 * y + the button height so the buttons are not clipped.
*>
fn void place_traffic_lights(ObjId window, double x, double y) {
	ObjId[3] buttons;
	for (long i = 0; i < 3; i++) {
		buttons[i] = window.send(ObjId, "standardWindowButton:", i);
		if (!buttons[i]) return;
	}

	NSRect close = buttons[0].send(NSRect, "frame");
	double spacing = buttons[1].send(NSRect, "frame").x - close.x;
	ObjId bar = buttons[0].send(ObjId, "superview"); // NSTitlebarView
	ObjId container = bar ? bar.send(ObjId, "superview") : null; // NSTitlebarContainerView
	ObjId theme = container ? container.send(ObjId, "superview") : null; // the window's frame view
	if (!theme) return;

	NSRect frame = theme.send(NSRect, "frame");
	double height = 2 * y + close.h;
	// AppKit's y axis points up: the container sits at the top of the frame view, the buttons at its top
	container.send_void("setFrame:", (NSRect) { 0, frame.h - height, frame.w, height });
	foreach (i, button : buttons) {
		button.send_void("setFrameOrigin:", (NSPoint) { x + i * spacing, height - y - close.h });
	}
}

// The MacWindow of a QbuiView; null once the window closed.
fn MacWindow* window_of(ObjId view) @private {
	if (!view) return null;
	void* w;
	view.get_ivar("qbui_window", &w);
	return w;
}

fn ObjId ns_cursor(Cursor cursor) @private {
	ZString name;
	switch (cursor) {
		case DEFAULT:
		case WAIT: // AppKit has no public wait cursor
			name = "arrowCursor";
		case TEXT: name = "IBeamCursor";
		case CROSSHAIR: name = "crosshairCursor";
		case POINTER: name = "pointingHandCursor";
		case EW_RESIZE: name = "resizeLeftRightCursor";
		case NS_RESIZE: name = "resizeUpDownCursor";
		case NOT_ALLOWED: name = "operationNotAllowedCursor";
		case MOVE: name = "openHandCursor";
		// private but long-standing selectors, as SDL uses them; arrow where they are missing
		case NWSE_RESIZE: name = "_windowResizeNorthWestSouthEastCursor";
		case NESW_RESIZE: name = "_windowResizeNorthEastSouthWestCursor";
		case PROGRESS: name = "busyButClickableCursor";
	}
	ObjClass cursors = objc::@class("NSCursor");
	ObjSel sel = objc::sel_registerName(name);
	if (!cursors.send(bool, "respondsToSelector:", sel)) sel = objc::sel_registerName("arrowCursor");
	return ((objc::SendId)&objc::msgSend)((ObjId)cursors, sel);
}

<* Show `title` in the title bar. *>
fn void MacWindow.set_title(&self, String title) @dynamic {
	void* pool = objc::pool_push();
	defer objc::pool_pop(pool);
	self.options.title.free(self.mac.allocator);
	self.options.title = title.copy(self.mac.allocator);
	self.window.send_void("setTitle:", nsstring(title));
}

<* Show unsaved changes as a dot in the close button. *>
fn void MacWindow.set_edited(&self, bool edited) @dynamic {
	void* pool = objc::pool_push();
	defer objc::pool_pop(pool);
	self.window.send_void("setDocumentEdited:", edited);
}
