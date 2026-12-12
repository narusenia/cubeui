// qbui's Surface on X11: a top-level window drawn through a Vulkan swapchain, whose X events become qbui's.
module qbui_linux;
import qbui, text, std::collections::list, std::math, qbui_vulkan, qbui_vulkan::vk, qbui_linux::x11, qbui_linux::logging;

<* Logical pixels per notch of a mouse wheel. *>
const float SCROLL_UNIT = 10;
<* Longest time between two presses of a double click, in milliseconds. *>
const ulong DOUBLE_CLICK_MS = 400;
<* Farthest the pointer may move between two presses of a double click, in physical pixels. *>
const int DOUBLE_CLICK_DISTANCE = 4;

// _NET_WM_MOVERESIZE directions, from the EWMH specification.
const CLong MOVERESIZE_MOVE @private = 8;

<* An Xlib window, its input context and its swapchain. *>
struct XlibWindow (Surface) {
	Xlib* platform;
	XWindow window;
	Colormap colormap;
	Xic ic; // null without an input method
	Swapchain swapchain;
	WindowOptions options;
	ulong window_id;
	uint width, height; // physical pixels
	WindowAreaFn area;
	void* area_data;
	RedrawFn redraw;
	void* redraw_data;
	Cursor cursor; // what the app asked for
	Cursor shown; // what the pointer shows: `cursor`, or a resize arrow over an edge
	WindowArea edge; // the resize edge under the pointer, NORMAL when none
	bool relative; // the pointer is hidden and warped back to `held_x`, `held_y` after each move
	int held_x, held_y; // physical pixels: where the pointer went relative
	int pointer_x, pointer_y; // physical pixels: where the last motion or press was
	bool text_input;
	bool focused;
	float[4] caret; // logical pixels: x, y, w, h
	bool composing;
	List{uint} preedit; // the composition, as code points
	List{XimFeedback} feedback; // per code point of `preedit`
	bool[256] keys_down; // by key code, to tell repeats
	ulong last_press_time; // to count clicks
	uint last_press_button;
	int last_press_x, last_press_y;
	uint clicks;
	XWindow drag_source; // the client dragging over the window, 0 when none
	bool drag_files; // whether it offers files
	bool edited; // shown as `*` before the title
	int drag_x, drag_y; // physical pixels: where it was last
}

<*
 Open a window as `options` says, setting up the shared renderer with the first one. Fails, after logging why, when
 Xlib or Vulkan refuses.
*>
fn Surface? Xlib.open_window(&self, WindowOptions options) @dynamic {
	self.init_renderer()!;
	XlibWindow* w = alloc::new(self.allocator, XlibWindow);
	w.platform = self;
	w.options = options;
	w.options.title = options.title.copy(self.allocator); // the caller's string may not outlive the window
	w.window_id = ++self.last_window_id;
	w.preedit.init(self.allocator);
	w.feedback.init(self.allocator);
	defer catch w.close();
	create(w)!;
	self.windows.push(w);
	float[<2>] size = w.size();
	logging::info("opened window \"%s\" %.0fx%.0f at pixel density %.2f", options.title, size.x, size.y, self.scale);
	return w;
}

fn void? create(XlibWindow* self) @private {
	Xlib* p = self.platform;
	x11::Display* d = p.display;
	WindowOptions options = self.options;
	self.width = (uint)((options.width ?: 800) * p.scale);
	self.height = (uint)((options.height ?: 600) * p.scale);

	// a transparent window needs a visual with alpha, which compositors blend
	XVisualInfo info;
	x11::Visual* visual = x11::default_visual(d, p.screen);
	int depth = x11::default_depth(d, p.screen);
	if (options.transparent && x11::match_visual_info(d, p.screen, 32, x11::TRUE_COLOR, &info)) {
		visual = info.visual;
		depth = 32;
	}
	self.colormap = x11::create_colormap(d, p.root, visual, x11::ALLOC_NONE);
	XSetWindowAttributes attributes = {
		.colormap = self.colormap,
		.event_mask = x11::KEY_PRESS_MASK | x11::KEY_RELEASE_MASK | x11::BUTTON_PRESS_MASK | x11::BUTTON_RELEASE_MASK
			| x11::POINTER_MOTION_MASK
			| x11::EXPOSURE_MASK
			| x11::STRUCTURE_NOTIFY_MASK
			| x11::FOCUS_CHANGE_MASK
	};
	CULong mask = x11::CW_COLORMAP | x11::CW_BORDER_PIXEL | x11::CW_BACK_PIXEL | x11::CW_EVENT_MASK;
	self.window = x11::create_window(
		d,
		p.root,
		0,
		0,
		self.width,
		self.height,
		0,
		depth,
		x11::INPUT_OUTPUT,
		visual,
		mask,
		&attributes
	);
	if (!self.window) {
		logging::error("XCreateWindow failed for \"%s\"", options.title);
		return X11_FAILED~;
	}
	set_properties(self);
	announce_drops(self);
	create_input_context(self);

	VkXlibSurfaceCreateInfoKHR surface_info = {
		.s_type = vk::STRUCTURE_TYPE_XLIB_SURFACE_CREATE_INFO_KHR,
		.display = d,
		.window = self.window
	};
	VkSurfaceKHR surface;
	qbui_vulkan::check(
		vk::create_xlib_surface(p.renderer.instance, &surface_info, null, &surface),
		"vkCreateXlibSurfaceKHR"
	)!;
	self.swapchain.init(&p.renderer, surface, options.transparent)!;
	x11::map_window(d, self.window);
	x11::flush(d);
}

// The title, the close protocol, size limits, decorations and stacking, set before the window is mapped.
fn void set_properties(XlibWindow* self) @private {
	Xlib* p = self.platform;
	x11::Display* d = p.display;
	WindowOptions* options = &self.options;
	show_title(self);
	XClassHint class_hint = { "qbui", "qbui" };
	x11::set_class_hint(d, self.window, &class_hint);
	x11::set_wm_protocols(d, self.window, &p.atoms.wm_delete_window, 1);

	XSizeHints hints;
	if (options.min_width || options.min_height) {
		hints.flags |= x11::P_MIN_SIZE;
		hints.min_width = (int)(options.min_width * p.scale);
		hints.min_height = (int)(options.min_height * p.scale);
	}
	if (options.fixed_size) {
		hints.flags |= x11::P_MIN_SIZE | x11::P_MAX_SIZE;
		hints.min_width = hints.max_width = (int)self.width;
		hints.min_height = hints.max_height = (int)self.height;
	}
	x11::set_wm_normal_hints(d, self.window, &hints);

	if (options.titlebar == NONE) {
		CLong[5] motif = { 2, 0, 0, 0, 0 }; // flags: decorations; decorations: none
		x11::change_property(d, self.window, p.atoms.motif_wm_hints, p.atoms.motif_wm_hints, 32, 0, &motif, 5);
	}
	if (options.always_on_top) {
		x11::change_property(
			d,
			self.window,
			p.atoms.net_wm_state,
			x11::XA_ATOM,
			32,
			x11::PROP_MODE_REPLACE,
			&p.atoms.net_wm_state_above,
			1
		);
	}
}

<* Close and release the window. *>
fn void XlibWindow.minimize(&self) @dynamic {
	Xlib* p = self.platform;
	x11::iconify_window(p.display, self.window, x11::default_screen(p.display));
	x11::flush(p.display);
}

fn void XlibWindow.toggle_maximized(&self) @dynamic => toggle_maximized(self);

fn void XlibWindow.close(&self) @dynamic {
	Xlib* p = self.platform;
	self.swapchain.free();
	if (self.ic) x11::destroy_ic(self.ic);
	if (self.window) {
		x11::destroy_window(p.display, self.window);
		logging::info("closed window \"%s\"", self.options.title);
	}
	if (self.colormap) x11::free_colormap(p.display, self.colormap);
	x11::flush(p.display);
	foreach (i, w : p.windows) {
		if (w == self) {
			p.windows.remove_at(i);
			break;
		}
	}
	self.preedit.free();
	self.feedback.free();
	self.options.title.free(p.allocator);
	alloc::free(p.allocator, self);
}

<* The id that the window's events carry. *>
fn ulong XlibWindow.id(&self) @dynamic => self.window_id;

<* The size of the window in logical pixels. *>
fn float[<2>] XlibWindow.size(
	&self
) @dynamic => { self.width / self.platform.scale, self.height / self.platform.scale };

<* Physical pixels per logical pixel; one for the whole screen, from Xft.dpi. *>
fn float XlibWindow.scale(&self) @dynamic => self.platform.scale;

<* Ask `area`, with `data`, what a point under a press does; DRAG moves the window. *>
fn void XlibWindow.set_window_area(&self, WindowAreaFn area, void* data) @dynamic {
	self.area = area;
	self.area_data = data;
}

<* Kept for the interface: Xlib does not block the app's loop while the user resizes. *>
fn void XlibWindow.set_redraw(&self, RedrawFn redraw, void* data) @dynamic {
	self.redraw = redraw;
	self.redraw_data = data;
}

<* Show `cursor` while the pointer is over the window. *>
fn void XlibWindow.set_cursor(&self, Cursor cursor) @dynamic {
	self.cursor = cursor;
	if (self.edge == NORMAL) show_cursor(self, cursor);
}

<*
 Hide the pointer while `on` and warp it back where it was after each move, so moves report deltas past the edge of
 the screen; it shows again there.
*>
fn void XlibWindow.set_relative_pointer(&self, bool on) @dynamic {
	if (on == self.relative) return;
	Xlib* p = self.platform;
	self.relative = on;
	if (!on) {
		// what showed before; 0 (None), when it was never made, is the default arrow
		x11::define_cursor(p.display, self.window, p.cursors[self.shown.ordinal]);
		return;
	}
	self.held_x = self.pointer_x;
	self.held_y = self.pointer_y;
	if (!p.blank) {
		char[1] none;
		Pixmap empty = x11::create_bitmap_from_data(p.display, self.window, &none, 1, 1);
		x11::XColor black;
		p.blank = x11::create_pixmap_cursor(p.display, empty, empty, &black, &black, 0, 0);
		x11::free_pixmap(p.display, empty);
	}
	x11::define_cursor(p.display, self.window, p.blank);
}

// Send how far a relative pointer moved from where it is held, and warp it back; the warp's own motion moves it by 0.
fn void relative_motion(XlibWindow* self, x11::XMotionEvent* e) @private {
	int dx = e.x - self.held_x;
	int dy = e.y - self.held_y;
	if (!dx && !dy) return;
	Xlib* p = self.platform;
	x11::warp_pointer(p.display, 0, self.window, 0, 0, 0, 0, self.held_x, self.held_y);
	Event event = pointer_event(self, POINTER_MOVE, self.held_x, self.held_y, 0, e.state);
	event.dx = dx / p.scale;
	event.dy = dy / p.scale;
	p.push(event);
}

fn void show_cursor(XlibWindow* self, Cursor cursor) @private {
	if (cursor == self.shown) return;
	self.shown = cursor;
	Xlib* p = self.platform;
	if (!p.cursors[cursor.ordinal]) p.cursors[cursor.ordinal] = x11::create_font_cursor(p.display, font_cursor(cursor));
	if (self.relative) return; // hidden until the drag ends, which shows `shown`
	x11::define_cursor(p.display, self.window, p.cursors[cursor.ordinal]);
}

// The cursor font's shape for `cursor`; Xlib takes the cursor theme's image of that name where there is one.
fn uint font_cursor(Cursor cursor) @private {
	switch (cursor) {
		case DEFAULT: return x11::XC_LEFT_PTR;
		case TEXT: return x11::XC_XTERM;
		case WAIT:
		case PROGRESS:
			return x11::XC_WATCH;
		case CROSSHAIR: return x11::XC_CROSSHAIR;
		case POINTER: return x11::XC_HAND2;
		case EW_RESIZE: return x11::XC_SB_H_DOUBLE_ARROW;
		case NS_RESIZE: return x11::XC_SB_V_DOUBLE_ARROW;
		case NWSE_RESIZE: return x11::XC_BOTTOM_RIGHT_CORNER;
		case NESW_RESIZE: return x11::XC_BOTTOM_LEFT_CORNER;
		case MOVE: return x11::XC_FLEUR;
		case NOT_ALLOWED: return x11::XC_X_CURSOR;
	}
}

<*
 Clear the window to `clear`, draw `quads` and present the frame; glyph quads sample `glyphs`, image quads `images`,
 custom shader quads use `shaders`.
*>
fn void XlibWindow.draw(
	&self,
	Color clear,
	Quad[] quads,
	text::Atlas* glyphs,
	Images* images,
	ShaderSource[] shaders,
	ExternalTexture[] external_textures
) @dynamic {
	Xlib* p = self.platform;
	self.swapchain.draw(
		self.width,
		self.height,
		clear,
		quads,
		self.size(),
		p.scale,
		glyphs,
		images,
		shaders,
		external_textures
	);
	p.drawn = true;
}

<* Translate the X event `e` of this window into qbui events on the platform's queue. *>
fn void XlibWindow.handle(&self, XEvent* e) {
	Xlib* p = self.platform;
	switch (e.type) {
		case x11::KEY_PRESS: key_press(self, &e.xkey);
		case x11::KEY_RELEASE:
			self.keys_down[e.xkey.keycode & 0xFF] = false;
			p.push(
				{ .kind = KEY_UP, .window = self.window_id, .key = key_of(&e.xkey), .mods = modifiers(e.xkey.state) }
			);
		case x11::BUTTON_PRESS: button_press(self, &e.xbutton);
		case x11::BUTTON_RELEASE:
			uint button = button_of(e.xbutton.button);
			if (!button) return;
			p.push(pointer_event(self, POINTER_UP, e.xbutton.x, e.xbutton.y, button, e.xbutton.state));
		case x11::MOTION_NOTIFY:
			if (self.relative) return relative_motion(self, &e.xmotion);
			self.pointer_x = e.xmotion.x;
			self.pointer_y = e.xmotion.y;
			follow_edge(self, e.xmotion.x, e.xmotion.y);
			p.push(pointer_event(self, POINTER_MOVE, e.xmotion.x, e.xmotion.y, 0, e.xmotion.state));
		case x11::CONFIGURE_NOTIFY:
			uint width = (uint)e.xconfigure.width;
			uint height = (uint)e.xconfigure.height;
			if (width == self.width && height == self.height) return;
			self.width = width;
			self.height = height;
			p.push({ .kind = RESIZE, .window = self.window_id });
		case x11::EXPOSE: p.push({ .kind = REDRAW, .window = self.window_id });
		case x11::FOCUS_IN:
			self.focused = true;
			if (self.ic && self.text_input) x11::set_ic_focus(self.ic);
		case x11::FOCUS_OUT:
			self.focused = false;
			if (self.ic) x11::unset_ic_focus(self.ic);
		case x11::CLIENT_MESSAGE:
			if (handle_xdnd(self, &e.xclient)) return;
			if (e.xclient.message_type == p.atoms.wm_protocols && (Atom)e.xclient.data[0] == p.atoms.wm_delete_window) {
				p.push({ .kind = CLOSE, .window = self.window_id });
			}
	}
}

fn Event pointer_event(XlibWindow* self, EventKind kind, int x, int y, uint button, uint state) @private {
	float scale = self.platform.scale;
	return {
		.kind = kind,
		.window = self.window_id,
		.x = x / scale,
		.y = y / scale,
		.button = button,
		.clicks = kind == POINTER_MOVE ? 0 : self.clicks,
		.mods = modifiers(state)
	};
}

// qbui's button number of X button `button`: 1 left, 2 middle, 3 right, 4 and 5 back and forward; 0 for the wheel.
fn uint button_of(uint button) @private {
	switch (button) {
		case 1..3: return button;
		case 8..9: return button - 4;
		default: return 0;
	}
}

fn void button_press(XlibWindow* self, x11::XButtonEvent* e) @private {
	Xlib* p = self.platform;
	float scale = p.scale;
	switch (e.button) {
		case 4..7:
			float dx = e.button == 6 ? -SCROLL_UNIT : e.button == 7 ? SCROLL_UNIT : 0;
			float dy = e.button == 4 ? -SCROLL_UNIT : e.button == 5 ? SCROLL_UNIT : 0;
			p.push(
				{ .kind = SCROLL, .window = self.window_id, .x = e.x / scale, .y = e.y / scale, .dx = dx, .dy = dy }
			);
			return;
	}
	uint button = button_of(e.button);
	if (!button) return;
	count_click(self, e, button);
	if (button == 1 && move_or_resize(self, e)) return;
	self.pointer_x = e.x;
	self.pointer_y = e.y;
	p.push(pointer_event(self, POINTER_DOWN, e.x, e.y, button, e.state));
}

// X reports single presses; a press soon after the last one, near it and with the same button, counts one more.
fn void count_click(XlibWindow* self, x11::XButtonEvent* e, uint button) @private {
	bool near = math::abs(
		e.x - self.last_press_x
	) <= DOUBLE_CLICK_DISTANCE && math::abs(e.y - self.last_press_y) <= DOUBLE_CLICK_DISTANCE;
	bool soon = e.time - self.last_press_time <= DOUBLE_CLICK_MS;
	self.clicks = near && soon && button == self.last_press_button ? self.clicks + 1 : 1;
	self.last_press_time = e.time;
	self.last_press_button = button;
	self.last_press_x = e.x;
	self.last_press_y = e.y;
}

// The resize edge at (x, y), in logical pixels, of a resizable frameless window, which has no frame to resize it by.
fn WindowArea edge_at(XlibWindow* self, float x, float y) @private {
	if (self.options.titlebar != NONE || self.options.fixed_size) return NORMAL;
	return qbui::edge_area(self.size(), x, y);
}

// Show a resize arrow while the pointer, at (x, y) in physical pixels, is over an edge, and the app's cursor elsewhere.
fn void follow_edge(XlibWindow* self, int x, int y) @private {
	float scale = self.platform.scale;
	WindowArea edge = edge_at(self, x / scale, y / scale);
	if (edge == self.edge) return;
	self.edge = edge;
	switch (edge) {
		case NORMAL: show_cursor(self, self.cursor);
		case RESIZE_TOP_LEFT:
		case RESIZE_BOTTOM_RIGHT:
			show_cursor(self, NWSE_RESIZE);
		case RESIZE_TOP_RIGHT:
		case RESIZE_BOTTOM_LEFT:
			show_cursor(self, NESW_RESIZE);
		case RESIZE_TOP:
		case RESIZE_BOTTOM:
			show_cursor(self, NS_RESIZE);
		default: show_cursor(self, EW_RESIZE);
	}
}

// Let the window manager move or resize the window when the press is on an edge of a frameless window or `area` says
// it is on such an area; true when it did.
fn bool move_or_resize(XlibWindow* self, x11::XButtonEvent* e) @private {
	float scale = self.platform.scale;
	WindowArea area = edge_at(self, e.x / scale, e.y / scale);
	if (area == NORMAL && self.area) area = self.area(self.area_data, e.x / scale, e.y / scale);
	if (area == NORMAL) return false;
	Xlib* p = self.platform;
	if (area == DRAG && self.clicks == 2) {
		toggle_maximized(self);
		return true;
	}
	// directions 0 to 7 run clockwise from the top-left corner, as WindowArea's resize areas do
	CLong direction = area == DRAG ? MOVERESIZE_MOVE : (CLong)(area.ordinal - WindowArea.RESIZE_TOP_LEFT.ordinal);
	x11::ungrab_pointer(p.display, x11::CURRENT_TIME);
	send_to_root(self, p.atoms.net_wm_moveresize, { e.x_root, e.y_root, direction, 1, 1 });
	return true;
}

fn void toggle_maximized(XlibWindow* self) @private {
	Atoms* atoms = &self.platform.atoms;
	CLong toggle = 2; // _NET_WM_STATE_TOGGLE
	send_to_root(
		self,
		atoms.net_wm_state,
		{ toggle, (CLong)atoms.net_wm_state_maximized_horz, (CLong)atoms.net_wm_state_maximized_vert, 1, 0 }
	);
}

// Ask the window manager for something about this window, as EWMH client messages to the root window do.
fn void send_to_root(XlibWindow* self, Atom message, CLong[5] data) @private {
	Xlib* p = self.platform;
	XEvent e = {
		.xclient = {
			.type = x11::CLIENT_MESSAGE,
			.window = self.window,
			.message_type = message,
			.format = 32,
			.data = data
		}
	};
	x11::send_event(p.display, p.root, 0, x11::SUBSTRUCTURE_REDIRECT_MASK | x11::SUBSTRUCTURE_NOTIFY_MASK, &e);
	x11::flush(p.display);
}

// KEY_DOWN for the key, then TEXT for what it types while text input is on.
fn void key_press(XlibWindow* self, x11::XKeyEvent* e) @private {
	Xlib* p = self.platform;
	uint code = e.keycode & 0xFF;
	bool repeat = self.keys_down[code];
	self.keys_down[code] = true;
	// the input method sends back what it typed as key presses with key code 0
	if (code) p.push(
		{ .kind = KEY_DOWN, .window = self.window_id, .key = key_of(e), .mods = modifiers(e.state), .repeat = repeat }
	);
	if (self.text_input) type_text(self, e);
}

fn bool XlibWindow.show_menu(&self, MenuItem[] items, float x, float y) @dynamic => false;

<* Show `title` in the title bar. *>
fn void XlibWindow.set_title(&self, String title) @dynamic {
	self.options.title.free(self.platform.allocator);
	self.options.title = title.copy(self.platform.allocator);
	show_title(self);
}

<* Show unsaved changes as `*` before the title, as GTK and Qt apps do. *>
fn void XlibWindow.set_edited(&self, bool edited) @dynamic {
	self.edited = edited;
	show_title(self);
}

// Set WM_NAME and _NET_WM_NAME, which window managers that know UTF-8 prefer.
fn void show_title(XlibWindow* self) @private {
	Xlib* p = self.platform;
	@pool() {
		String text = self.edited ? string::tformat("*%s", self.options.title) : self.options.title;
		ZString title = text.zstr_tcopy();
		x11::utf8_set_wm_properties(p.display, self.window, title, title, null, 0, null, null, null);
		x11::change_property(
			p.display,
			self.window,
			p.atoms.net_wm_name,
			p.atoms.utf8_string,
			8,
			x11::PROP_MODE_REPLACE,
			title,
			(int)text.len
		);
		x11::flush(p.display);
	};
}
