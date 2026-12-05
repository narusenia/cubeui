// cubeui's Platform and Surface on SDL3: windows and their events; drawing goes through one shared Renderer.
module cubeui_sdl3;
import cubeui, text, cubeui_sdl3::sdl, cubeui_sdl3::cocoa, cubeui_sdl3::logging, std::os::env, std::math;

<* Logical pixels per unit of SDL's wheel amounts. *>
const float SCROLL_UNIT = 10;

<* Width of the band at the edge of a frameless window that resizes it, in logical pixels. *>
const float RESIZE_EDGE = 6;

<* SDL's system cursor for each `Cursor`. *>
const CInt[Cursor::len] SDL_CURSORS = {
	[Cursor.DEFAULT.ordinal] = sdl::SYSTEM_CURSOR_DEFAULT,
	[Cursor.TEXT.ordinal] = sdl::SYSTEM_CURSOR_TEXT,
	[Cursor.WAIT.ordinal] = sdl::SYSTEM_CURSOR_WAIT,
	[Cursor.CROSSHAIR.ordinal] = sdl::SYSTEM_CURSOR_CROSSHAIR,
	[Cursor.PROGRESS.ordinal] = sdl::SYSTEM_CURSOR_PROGRESS,
	[Cursor.NWSE_RESIZE.ordinal] = sdl::SYSTEM_CURSOR_NWSE_RESIZE,
	[Cursor.NESW_RESIZE.ordinal] = sdl::SYSTEM_CURSOR_NESW_RESIZE,
	[Cursor.EW_RESIZE.ordinal] = sdl::SYSTEM_CURSOR_EW_RESIZE,
	[Cursor.NS_RESIZE.ordinal] = sdl::SYSTEM_CURSOR_NS_RESIZE,
	[Cursor.MOVE.ordinal] = sdl::SYSTEM_CURSOR_MOVE,
	[Cursor.NOT_ALLOWED.ordinal] = sdl::SYSTEM_CURSOR_NOT_ALLOWED,
	[Cursor.POINTER.ordinal] = sdl::SYSTEM_CURSOR_POINTER,
};

<* SDL's hit test result for each `WindowArea`. *>
const CInt[WindowArea::len] SDL_HIT_TESTS = {
	[WindowArea.NORMAL.ordinal] = sdl::HITTEST_NORMAL,
	[WindowArea.DRAG.ordinal] = sdl::HITTEST_DRAGGABLE,
	[WindowArea.RESIZE_TOP_LEFT.ordinal] = sdl::HITTEST_RESIZE_TOPLEFT,
	[WindowArea.RESIZE_TOP.ordinal] = sdl::HITTEST_RESIZE_TOP,
	[WindowArea.RESIZE_TOP_RIGHT.ordinal] = sdl::HITTEST_RESIZE_TOPRIGHT,
	[WindowArea.RESIZE_RIGHT.ordinal] = sdl::HITTEST_RESIZE_RIGHT,
	[WindowArea.RESIZE_BOTTOM_RIGHT.ordinal] = sdl::HITTEST_RESIZE_BOTTOMRIGHT,
	[WindowArea.RESIZE_BOTTOM.ordinal] = sdl::HITTEST_RESIZE_BOTTOM,
	[WindowArea.RESIZE_BOTTOM_LEFT.ordinal] = sdl::HITTEST_RESIZE_BOTTOMLEFT,
	[WindowArea.RESIZE_LEFT.ordinal] = sdl::HITTEST_RESIZE_LEFT,
};

<* The SDL3 Platform: SDL itself, the GPU device every window shares, and the Renderer that draws into them. *>
struct Sdl (Platform) {
	Allocator allocator;
	void* device;
	Renderer renderer; // set up with the first window, whose swapchain format it needs
	void*[Cursor::len] cursors; // made on first use
	bool quit_after_frame; // CUBEUI_QUIT_AFTER_FIRST_FRAME=1: smoke tests of the examples
	bool drawn;
}

<* An SDL window, drawn by its platform's Renderer. *>
struct SdlWindow (Surface) {
	Sdl* sdl;
	void* window;
	WindowOptions options;
	WindowAreaFn area;
	void* area_data;
	RedrawFn redraw;
	void* redraw_data;
}

<*
 Start SDL and create the GPU device, in a new Sdl allocated with `allocator`; `close` frees it. Fails, after logging
 SDL's reason, with SDL_FAILED.
*>
fn Sdl*? start(Allocator allocator) {
	Sdl* self = alloc::new(allocator, Sdl);
	self.allocator = allocator;
	self.quit_after_frame = env::tget_var("CUBEUI_QUIT_AFTER_FIRST_FRAME") ?? "" == "1";
	// SDL turns off macOS's trackpad momentum unless asked; with it, wheel events keep coming after the fingers lift
	sdl::set_hint("SDL_MAC_SCROLL_MOMENTUM", "1");
	if (!sdl::init(sdl::INIT_VIDEO)) {
		alloc::free(allocator, self);
		return failed("SDL_Init")~;
	}
	self.device = sdl::create_gpu_device(sdl::SHADERFORMAT_MSL, false, null);
	if (!self.device) {
		self.close();
		return failed("SDL_CreateGPUDevice")~;
	}
	return self;
}

<* Release the renderer, the GPU device, the cursors and SDL, and free `self`. Close the windows first. *>
fn void Sdl.close(&self) @dynamic {
	if (self.device) {
		self.renderer.free();
		sdl::destroy_gpu_device(self.device);
	}
	foreach (cursor : self.cursors) if (cursor) sdl::destroy_cursor(cursor);
	sdl::quit();
	alloc::free(self.allocator, self);
}

<*
 Open a window as `options` says and claim it for the shared GPU device. When SDL refuses a step, logs SDL's reason,
 closes what was made and fails with SDL_FAILED.
*>
fn Surface? Sdl.open_window(&self, WindowOptions options) @dynamic {
	SdlWindow* w = alloc::new(self.allocator, SdlWindow);
	w.sdl = self;
	w.options = options;
	w.options.title = options.title.copy(self.allocator); // the caller's string may not outlive the window
	if (catch err = create(w)) {
		w.close();
		return err~;
	}
	return w;
}

fn void? create(SdlWindow* self) @private {
	WindowOptions options = self.options;
	ulong flags = sdl::WINDOW_HIGH_PIXEL_DENSITY;
	if (!options.fixed_size) flags |= sdl::WINDOW_RESIZABLE;
	if (options.titlebar == NONE) flags |= sdl::WINDOW_BORDERLESS;
	if (options.transparent) flags |= sdl::WINDOW_TRANSPARENT;
	if (options.always_on_top) flags |= sdl::WINDOW_ALWAYS_ON_TOP;
	self.window = sdl::create_window(
		options.title.zstr_tcopy(),
		options.width ? options.width : 800,
		options.height ? options.height : 600,
		flags
	);
	if (!self.window) return failed("SDL_CreateWindow")~;
	if (options.min_width || options.min_height) sdl::set_window_minimum_size(
		self.window,
		options.min_width,
		options.min_height
	);
	if (!sdl::set_window_hit_test(self.window, &hit_test, self)) return failed("SDL_SetWindowHitTest")~;
	if (!sdl::add_event_watch(&watch, self)) return failed("SDL_AddEventWatch")~;
	$if env::DARWIN:
		if (options.titlebar == TRANSPARENT) cocoa::transparent_titlebar(self.nswindow());
	$endif

	Sdl* platform = self.sdl;
	if (!sdl::claim_window_for_gpu_device(platform.device, self.window)) {
		return failed("SDL_ClaimWindowForGPUDevice")~;
	}
	if (!platform.renderer.pipeline) {
		platform.renderer.init(platform.device, sdl::get_gpu_swapchain_texture_format(platform.device, self.window))!;
	}

	float[<2>] size = self.size();
	logging::info(
		"opened window \"%s\" %.0fx%.0f at pixel density %.2f, GPU driver %s",
		options.title,
		size.x,
		size.y,
		self.scale(),
		sdl::get_gpu_device_driver(platform.device)
	);
}

<* Release the window from the GPU device and destroy it; also cleans up after an `open` that failed part way. *>
fn void SdlWindow.close(&self) @dynamic {
	sdl::remove_event_watch(&watch, self);
	if (self.window) {
		sdl::release_window_from_gpu_device(self.sdl.device, self.window);
		sdl::destroy_window(self.window);
		logging::info("closed window \"%s\"", self.options.title);
	}
	self.options.title.free(self.sdl.allocator);
	alloc::free(self.sdl.allocator, self);
}

<* SDL's id of the window, which its events carry. *>
fn ulong SdlWindow.id(&self) @dynamic => sdl::get_window_id(self.window);

<* Longest idle wait for an event, in milliseconds; how late a SIGINT or SIGTERM ends the app at most. *>
const int SIGNAL_POLL_MS = 250;

<*
 Take the next SDL event as a cubeui Event; with `wait`, block until one arrives or SIGNAL_POLL_MS pass. False when
 there is none.
 Events cubeui does not handle come back with kind NONE. With CUBEUI_QUIT_AFTER_FIRST_FRAME=1 in the environment,
 QUIT comes once a frame was drawn.
*>
fn bool Sdl.next_event(&self, Event* event, long wait_ms) @dynamic {
	if (self.quit_after_frame && self.drawn) {
		*event = { .kind = QUIT };
		return true;
	}

	SdlEvent e;
	// SDL turns SIGINT and SIGTERM into QUIT events, but they do not wake a wait; the timeout picks them up
	int timeout = wait_ms < 0 || wait_ms > SIGNAL_POLL_MS ? SIGNAL_POLL_MS : (int)wait_ms;
	if (!(wait_ms ? sdl::wait_event_timeout(&e, timeout) : sdl::poll_event(&e))) return false;
	*event = translate(&e);
	if (event.kind == RESIZE) logging::debug("window %d resized", event.window);
	return true;
}

<* Show `cursor`, one of SDL's system cursors, made the first time it is asked for. *>
fn void SdlWindow.set_cursor(&self, Cursor cursor) @dynamic {
	void** made = &self.sdl.cursors[cursor.ordinal];
	if (!*made) *made = sdl::create_system_cursor(SDL_CURSORS[cursor.ordinal]);
	if (!*made || !sdl::set_cursor(*made)) logging::warn("cannot show the %s cursor: %s", cursor, sdl::get_error());
}

<* Ask `area`, with `data`, what a point of the window does when SDL hit-tests it. *>
fn void SdlWindow.set_window_area(&self, WindowAreaFn area, void* data) @dynamic {
	self.area = area;
	self.area_data = data;
}

<* Start or stop SDL's text input, with the input method's candidates by `caret`. *>
fn void SdlWindow.set_text_input(&self, bool on, float[4] caret) @dynamic {
	if (!on) {
		if (!sdl::stop_text_input(self.window)) logging::warn("cannot stop text input: %s", sdl::get_error());
		return;
	}
	sdl::Rect rect = { (CInt)caret[0], (CInt)caret[1], (CInt)math::max(caret[2], 1f), (CInt)caret[3] };
	if (!sdl::set_text_input_area(
		self.window,
		&rect,
		0
	)) logging::warn("cannot place text input: %s", sdl::get_error());
	if (!sdl::start_text_input(self.window)) logging::warn("cannot start text input: %s", sdl::get_error());
}

<* Push an SDL user event, which a waiting `next_event` returns as NONE; SDL allows it from any thread. *>
fn void Sdl.wake(&self) @dynamic {
	SdlEvent e = { .type = sdl::EVENT_USER };
	if (!sdl::push_event(&e)) logging::warn("cannot wake the event loop: %s", sdl::get_error());
}

<* Whether the system shows dark windows. *>
fn bool Sdl.dark(&self) @dynamic => sdl::get_system_theme() == sdl::SYSTEM_THEME_DARK;

<* Put `text` on the system clipboard. *>
fn void Sdl.set_clipboard(&self, String text) @dynamic {
	@pool() {
		if (!sdl::set_clipboard_text(
			text.zstr_tcopy()
		)) logging::warn("cannot set the clipboard: %s", sdl::get_error());
	};
}

<* The text on the system clipboard, copied into `allocator`. *>
fn String Sdl.clipboard(&self, Allocator allocator) @dynamic {
	ZString text = sdl::get_clipboard_text();
	if (!text) return "";
	defer sdl::free(text);
	return text.str_view().copy(allocator);
}

<*
 Call `redraw` with `data` when SDL reports the window exposed, which during a live resize happens while `next_event`
 waits.
*>
fn void SdlWindow.set_redraw(&self, RedrawFn redraw, void* data) @dynamic {
	self.redraw = redraw;
	self.redraw_data = data;
}

// During a live resize the OS runs its own loop and the app's loop waits, so SDL sends EXPOSED to
// watchers on the main thread to have the window drawn there and then.
fn bool watch(void* data, SdlEvent* e) @private {
	SdlWindow* self = data;
	if (e.type != sdl::EVENT_WINDOW_EXPOSED || !self.redraw || !self.sdl.renderer.pipeline) return true;
	if (e.window.window_id == sdl::get_window_id(self.window)) self.redraw(self.redraw_data);
	return true;
}

<* The window's NSWindow on macOS; null where SDL has none. *>
fn void* SdlWindow.nswindow(
	&self
) => sdl::get_pointer_property(sdl::get_window_properties(self.window), sdl::PROP_WINDOW_COCOA_WINDOW_POINTER, null);

<* Resize handles at the edges of a frameless, resizable window, or NORMAL. *>
fn WindowArea edge_area(float x, float y, float w, float h) {
	bool left = x < RESIZE_EDGE;
	bool right = x >= w - RESIZE_EDGE;
	bool top = y < RESIZE_EDGE;
	bool bottom = y >= h - RESIZE_EDGE;

	if (top && left) return RESIZE_TOP_LEFT;
	if (top && right) return RESIZE_TOP_RIGHT;
	if (bottom && left) return RESIZE_BOTTOM_LEFT;
	if (bottom && right) return RESIZE_BOTTOM_RIGHT;
	if (top) return RESIZE_TOP;
	if (bottom) return RESIZE_BOTTOM;
	if (left) return RESIZE_LEFT;
	if (right) return RESIZE_RIGHT;
	return NORMAL;
}

// SDL asks this, while it handles events, what a point of the window does.
fn CInt hit_test(void* sdl_window, Point* area, void* data) @private {
	SdlWindow* self = data;
	float x = area.x;
	float y = area.y;

	if (self.options.titlebar == NONE && !self.options.fixed_size) {
		float[<2>] size = self.size();
		WindowArea edge = edge_area(x, y, size.x, size.y);
		if (edge != NORMAL) return SDL_HIT_TESTS[edge.ordinal];
	}

	if (!self.area) return sdl::HITTEST_NORMAL;
	return SDL_HIT_TESTS[self.area(self.area_data, x, y).ordinal];
}

<* The window's size in logical pixels. *>
fn float[<2>] SdlWindow.size(&self) @dynamic {
	CInt w, h;
	sdl::get_window_size(self.window, &w, &h);
	return { w, h };
}

<* Physical pixels per logical pixel. *>
fn float SdlWindow.scale(&self) @dynamic => sdl::get_window_pixel_density(self.window);

<*
 Clear the window to `clear`, draw `quads` and present the frame; glyph quads sample `glyphs`, image quads `images`.
 Skips the frame, with a warning, when SDL gives no command buffer. On macOS it then puts the traffic lights back where
 `options` wants
 them.
*>
fn void SdlWindow.draw(
	&self,
	Color clear,
	Quad[] quads,
	text::Atlas* glyphs,
	Images* images,
	ShaderSource[] shaders
) @dynamic {
	void* cmd = sdl::acquire_gpu_command_buffer(self.sdl.device);
	if (!cmd) {
		logging::warn("no GPU command buffer: %s; the frame is skipped", sdl::get_error());
		return;
	}

	void* target;
	if (sdl::wait_and_acquire_gpu_swapchain_texture(cmd, self.window, &target, null, null) && target) {
		self.sdl.renderer.draw(cmd, target, clear, quads, self.size(), self.scale(), glyphs, images, shaders);
	}
	sdl::submit_gpu_command_buffer(cmd);
	self.sdl.drawn = true;

	$if env::DARWIN:
		WindowOptions* options = &self.options;
		if (options.titlebar == TRANSPARENT && (options.traffic_lights.x || options.traffic_lights.y)) {
			cocoa::place_traffic_lights(self.nswindow(), options.traffic_lights.x, options.traffic_lights.y);
		}
	$endif
}

fn Modifiers modifiers(
	ushort mod
) @private => {
	.shift = (mod & sdl::KMOD_SHIFT) != 0,
	.ctrl = (mod & sdl::KMOD_CTRL) != 0,
	.alt = (mod & sdl::KMOD_ALT) != 0,
	.cmd = (mod & sdl::KMOD_GUI) != 0,
};

fn Event translate(SdlEvent* e) @private {
	Event event = translate_kind(e);
	// the events of the application as a whole carry no window id
	if (e.type != sdl::EVENT_QUIT && e.type != sdl::EVENT_SYSTEM_THEME_CHANGED) event.window = e.window.window_id;
	return event;
}

fn Event translate_kind(SdlEvent* e) @private {
	switch (e.type) {
		case sdl::EVENT_QUIT: return { .kind = QUIT };
		case sdl::EVENT_WINDOW_CLOSE_REQUESTED: return { .kind = CLOSE };
		case sdl::EVENT_WINDOW_PIXEL_SIZE_CHANGED: return { .kind = RESIZE };
		case sdl::EVENT_WINDOW_EXPOSED: return { .kind = REDRAW };
		case sdl::EVENT_SYSTEM_THEME_CHANGED: return { .kind = APPEARANCE };
		case sdl::EVENT_MOUSE_MOTION: return { .kind = POINTER_MOVE, .x = e.motion.x, .y = e.motion.y };
		case sdl::EVENT_MOUSE_BUTTON_DOWN:
		case sdl::EVENT_MOUSE_BUTTON_UP:
			return {
				.kind = e.type == sdl::EVENT_MOUSE_BUTTON_DOWN ? POINTER_DOWN : POINTER_UP,
				.x = e.button.x,
				.y = e.button.y,
				.button = e.button.button,
				.clicks = e.button.clicks,
				.mods = modifiers(sdl::get_mod_state())
			};
		case sdl::EVENT_MOUSE_WHEEL:
			// shortcut: macOS units (SDL gives a tenth of a point for trackpads, lines for wheels); measure on each OS
			return {
				.kind = SCROLL,
				.x = e.wheel.mouse_x,
				.y = e.wheel.mouse_y,
				.dx = e.wheel.x * SCROLL_UNIT,
				.dy = -e.wheel.y * SCROLL_UNIT
			};
		case sdl::EVENT_KEY_DOWN:
		case sdl::EVENT_KEY_UP:
			// the key without modifiers (SDL applies Option, which makes dead keys on macOS); values are SDL's
			return {
				.kind = e.type == sdl::EVENT_KEY_DOWN ? KEY_DOWN : KEY_UP,
				.key = (Key)sdl::get_key_from_scancode(e.key.scancode, 0, true),
				.mods = modifiers(e.key.mod),
				.repeat = e.key.repeat
			};
		case sdl::EVENT_TEXT_INPUT: return { .kind = TEXT, .text = e.text.text.str_view() };
		case sdl::EVENT_DROP_FILE: return { .kind = FILE_DROP, .x = e.drop.x, .y = e.drop.y, .text = e.drop.data.str_view() };
		case sdl::EVENT_DROP_COMPLETE: return { .kind = FILE_DROP_END, .x = e.drop.x, .y = e.drop.y };
		case sdl::EVENT_TEXT_EDITING:
			return {
				.kind = COMPOSE,
				.text = e.edit.text.str_view(),
				.selection_start = e.edit.start,
				.selection_length = e.edit.length
			};
		default: return { .kind = NONE };
	}
}
