// qbui's Surface on Win32: a top-level window drawn through a Vulkan swapchain, whose messages become qbui's events.
module qbui_windows @feat(WIN32);
import qbui, text, std::math, std::os::win32, qbui_windows::imm, qbui_vulkan, qbui_vulkan::vk, qbui_windows::winapi, qbui_windows::dwm, qbui_windows::shell, qbui_windows::logging;

<* Logical pixels per notch of a mouse wheel. *>
const float SCROLL_UNIT = 10;
<* What one notch of a mouse wheel sends. *>
const float WHEEL_DELTA = 120;

<* A Win32 window and its swapchain. *>
struct Win32Window (Surface) {
	Win32* platform;
	Win32_HWND hwnd;
	Swapchain swapchain;
	WindowOptions options;
	ulong window_id;
	uint width, height; // physical pixels of the client area
	bool relative; // the pointer is hidden and set back to `held` after each move
	Win32_POINT held; // client pixels: where the pointer went relative
	float pixel_scale; // physical pixels per logical pixel, of the monitor the window is on
	WindowAreaFn area;
	void* area_data;
	RedrawFn redraw;
	void* redraw_data;
	Cursor cursor;
	bool text_input;
	float[4] caret; // logical pixels: x, y, w, h
	Char16 high_surrogate; // of a character typed in two WM_CHAR messages
	bool composing; // the input method holds a composition the app shows
	bool sizing; // inside the modal loop of a move or resize
	bool edited; // shown as `*` before the title
	Win32_LONG last_press_time; // to count clicks
	uint last_press_button;
	int last_press_x, last_press_y;
	uint clicks;
}

<*
 Open a window as `options` says, setting up the shared renderer with the first one. Fails, after logging why, when
 Win32 or Vulkan refuses.
*>
fn Surface? Win32.open_window(&self, WindowOptions options) @dynamic {
	self.init_renderer()!;
	Win32Window* w = alloc::new(self.allocator, Win32Window);
	w.platform = self;
	w.options = options;
	w.options.title = options.title.copy(self.allocator); // the caller's string may not outlive the window
	w.window_id = ++self.last_window_id;
	self.windows.push(w);
	defer catch w.close();
	create(w)!;
	float[<2>] size = w.size();
	logging::info("opened window \"%s\" %.0fx%.0f at pixel density %.2f", options.title, size.x, size.y, w.pixel_scale);
	return w;
}

fn Win32_DWORD style_of(WindowOptions* options) @private {
	Win32_DWORD style = winapi::WS_OVERLAPPEDWINDOW;
	if (options.fixed_size) style &= ~(winapi::WS_THICKFRAME | winapi::WS_MAXIMIZEBOX);
	return style;
}

fn void? create(Win32Window* self) @private {
	Win32* p = self.platform;
	WindowOptions* options = &self.options;
	Win32_DWORD style = style_of(options);
	Win32_DWORD ex_style = winapi::WS_EX_APPWINDOW | (options.always_on_top ? winapi::WS_EX_TOPMOST : 0);
	@pool() {
		self.hwnd = win32::createWindowExW(
			ex_style,
			(Win32_LPCWSTR)CLASS_NAME.to_temp_wstring()!!,
			(Win32_LPCWSTR)options.title.to_temp_wstring() ?? (Win32_LPCWSTR)"".to_temp_wstring()!!,
			style,
			winapi::CW_USEDEFAULT,
			winapi::CW_USEDEFAULT,
			winapi::CW_USEDEFAULT,
			winapi::CW_USEDEFAULT,
			null,
			null,
			p.instance,
			null
		);
	};
	if (!self.hwnd) {
		logging::error("CreateWindowExW failed for \"%s\" with error %d", options.title, win32::getLastError());
		return WIN32_FAILED~;
	}
	win32::setWindowLongPtrW(self.hwnd, win32::GWLP_USERDATA, (iptr)self);
	attach_menu_bar(self);
	shell::drag_accept_files(self.hwnd, 1);

	// sized once the monitor's pixel density is known; the frame grows around the client area
	self.pixel_scale = (float)winapi::get_dpi_for_window(self.hwnd) / winapi::USER_DEFAULT_SCREEN_DPI;
	self.width = (uint)((options.width ?: 800) * self.pixel_scale);
	self.height = (uint)((options.height ?: 600) * self.pixel_scale);
	Win32_SIZE outer = outer_size(self, self.width, self.height);
	win32::setWindowPos(
		self.hwnd,
		null,
		0,
		0,
		outer.cx,
		outer.cy,
		winapi::SWP_NOMOVE | winapi::SWP_NOZORDER | winapi::SWP_NOACTIVATE | winapi::SWP_FRAMECHANGED
	);
	self.set_dark_frame(p.prefers_dark);
	if (options.titlebar == NONE) frame_frameless(self);

	VkWin32SurfaceCreateInfoKHR surface_info = {
		.s_type = vk::STRUCTURE_TYPE_WIN32_SURFACE_CREATE_INFO_KHR,
		.instance = p.instance,
		.window = self.hwnd
	};
	VkSurfaceKHR surface;
	qbui_vulkan::check(
		vk::create_win32_surface(p.renderer.instance, &surface_info, null, &surface),
		"vkCreateWin32SurfaceKHR"
	)!;
	self.swapchain.init(&p.renderer, surface, options.transparent)!;
	enable_input_method(self, false); // until the app asks for text input
	win32::showWindow(self.hwnd, win32::SW_SHOWNORMAL);
}

// The window size whose client area is `width` x `height` physical pixels; frameless windows have none around it.
fn Win32_SIZE outer_size(Win32Window* self, uint width, uint height) @private {
	if (self.options.titlebar == NONE) return { (CInt)width, (CInt)height };
	Win32_RECT rect = { 0, 0, (CInt)width, (CInt)height };
	Win32_UINT dpi = (Win32_UINT)(self.pixel_scale * winapi::USER_DEFAULT_SCREEN_DPI);
	Win32_BOOL menu = winapi::get_menu(self.hwnd) ? 1 : 0; // the menu bar takes height from the window, not the client
	winapi::adjust_window_rect_ex_for_dpi(&rect, style_of(&self.options), menu, 0, dpi);
	return { rect.right - rect.left, rect.bottom - rect.top };
}

// A frameless window removes its frame in WM_NCCALCSIZE, which also loses what DWM draws around it. Extending the
// DWM frame into the client area brings back the shadow and the one-pixel border (the app paints over the extended
// part), and Windows 11 rounds the corners when asked; older versions ignore the corner attribute.
fn void frame_frameless(Win32Window* self) @private {
	dwm::Margins margins = { 1, 1, 1, 1 };
	dwm::extend_frame_into_client_area(self.hwnd, &margins);
	Win32_DWORD round = dwm::DWMWCP_ROUND;
	win32::dwmSetWindowAttribute(
		self.hwnd,
		(Win32_DWMWINDOWATTRIBUTE)dwm::DWMWA_WINDOW_CORNER_PREFERENCE,
		&round,
		Win32_DWORD::size
	);
}

<* Draw the title bar dark or light, as the apps theme is; ignored before Windows 10 20H1. *>
fn void Win32Window.set_dark_frame(&self, bool dark) {
	Win32_BOOL on = dark ? 1 : 0;
	win32::dwmSetWindowAttribute(
		self.hwnd,
		(Win32_DWMWINDOWATTRIBUTE)winapi::DWMWA_USE_IMMERSIVE_DARK_MODE,
		&on,
		Win32_BOOL::size
	);
}

<* Close and release the window. *>
fn void Win32Window.minimize(&self) @dynamic => win32::showWindow(self.hwnd, winapi::SW_MINIMIZE);

fn void Win32Window.toggle_maximized(&self) @dynamic {
	win32::showWindow(self.hwnd, winapi::is_zoomed(self.hwnd) != 0 ? winapi::SW_RESTORE : winapi::SW_MAXIMIZE);
}

fn void Win32Window.close(&self) @dynamic {
	Win32* p = self.platform;
	self.swapchain.free();
	if (self.hwnd) {
		win32::setWindowLongPtrW(self.hwnd, win32::GWLP_USERDATA, 0);
		win32::destroyWindow(self.hwnd);
		logging::info("closed window \"%s\"", self.options.title);
	}
	foreach (i, w : p.windows) {
		if (w == self) {
			p.windows.remove_at(i);
			break;
		}
	}
	self.options.title.free(p.allocator);
	alloc::free(p.allocator, self);
}

<* The id that the window's events carry. *>
fn ulong Win32Window.id(&self) @dynamic => self.window_id;

<* The size of the client area in logical pixels. *>
fn float[<2>] Win32Window.size(&self) @dynamic => { self.width / self.pixel_scale, self.height / self.pixel_scale };

<* Physical pixels per logical pixel, of the monitor the window is on. *>
fn float Win32Window.scale(&self) @dynamic => self.pixel_scale;

<* Ask `area`, with `data`, what a point does; DRAG moves the window and the RESIZE areas resize it. *>
fn void Win32Window.set_window_area(&self, WindowAreaFn area, void* data) @dynamic {
	self.area = area;
	self.area_data = data;
}

<* Ask `redraw`, with `data`, for frames while the user moves or resizes the window, when Win32 runs its own loop. *>
fn void Win32Window.set_redraw(&self, RedrawFn redraw, void* data) @dynamic {
	self.redraw = redraw;
	self.redraw_data = data;
}

<* Show `cursor` while the pointer is over the client area. *>
fn void Win32Window.set_cursor(&self, Cursor cursor) @dynamic {
	if (cursor == self.cursor) return;
	self.cursor = cursor;
	if (!self.relative) win32::setCursor(cursor_handle(cursor));
}

<*
 Hide the pointer while `on` and set it back where it was after each move, so moves report deltas past the edge of
 the screen; it shows again there.
*>
fn void Win32Window.set_relative_pointer(&self, bool on) @dynamic {
	if (on == self.relative) return;
	self.relative = on;
	if (!on) {
		win32::setCursor(cursor_handle(self.cursor));
		return;
	}
	win32::getCursorPos(&self.held);
	win32::screenToClient(self.hwnd, &self.held);
	win32::setCursor(null);
}

// Send how far a relative pointer moved from where it is held, and set it back; that move moves it by 0.
fn void relative_move(Win32Window* self, Win32_LPARAM lparam) @private {
	int dx = (short)(lparam & 0xFFFF) - self.held.x;
	int dy = (short)((lparam >> 16) & 0xFFFF) - self.held.y;
	if (!dx && !dy) return;
	Win32_POINT back = self.held;
	win32::clientToScreen(self.hwnd, &back);
	win32::setCursorPos(back.x, back.y);
	self.platform.push(
		{
			.kind = POINTER_MOVE,
			.window = self.window_id,
			.x = self.held.x / self.pixel_scale,
			.y = self.held.y / self.pixel_scale,
			.dx = dx / self.pixel_scale,
			.dy = dy / self.pixel_scale,
			.mods = modifiers()
		}
	);
}

fn Win32_HCURSOR cursor_handle(Cursor cursor) @private {
	int id;
	switch (cursor) {
		case DEFAULT: id = win32::IDC_ARROW;
		case TEXT: id = win32::IDC_IBEAM;
		case WAIT: id = win32::IDC_WAIT;
		case PROGRESS: id = win32::IDC_APPSTARTING;
		case CROSSHAIR: id = win32::IDC_CROSS;
		case POINTER: id = win32::IDC_HAND;
		case EW_RESIZE: id = win32::IDC_SIZEWE;
		case NS_RESIZE: id = win32::IDC_SIZENS;
		case NWSE_RESIZE: id = win32::IDC_SIZENWSE;
		case NESW_RESIZE: id = win32::IDC_SIZENESW;
		case MOVE: id = win32::IDC_SIZEALL;
		case NOT_ALLOWED: id = win32::IDC_NO;
	}
	// system cursors are shared and never freed
	return win32::loadCursorW(null, (Win32_LPCWSTR)(iptr)id);
}

<* Receive TEXT and COMPOSE events while `on`, with the input method's candidates placed by `caret`. *>
fn void Win32Window.set_text_input(&self, bool on, float[4] caret) @dynamic {
	bool moved = caret != self.caret;
	self.caret = caret;
	if (on != self.text_input) {
		self.text_input = on;
		if (!on) self.high_surrogate = 0;
		enable_input_method(self, on);
	}
	if (on && moved) place_candidates(self);
}

<*
 Clear the window to `clear`, draw `quads` and present the frame; glyph quads sample `glyphs`, image quads `images`,
 custom shader quads use `shaders`.
*>
fn void Win32Window.draw(
	&self,
	Color clear,
	Quad[] quads,
	text::Atlas* glyphs,
	Images* images,
	ShaderSource[] shaders,
	ExternalTexture[] external_textures
) @dynamic {
	if (!self.width || !self.height) return; // minimized
	self.swapchain.draw(
		self.width,
		self.height,
		clear,
		quads,
		self.size(),
		self.pixel_scale,
		glyphs,
		images,
		shaders,
		external_textures
	);
	self.platform.drawn = true;
}

// Every message of qbui's windows; the helper has its own procedure once it was made.
fn Win32_LRESULT window_proc(Win32_HWND hwnd, Win32_UINT msg, Win32_WPARAM wparam, Win32_LPARAM lparam) @private {
	Win32Window* self = (Win32Window*)win32::getWindowLongPtrW(hwnd, win32::GWLP_USERDATA);
	if (!self || self.hwnd != hwnd) return win32::defWindowProcW(hwnd, msg, wparam, lparam);
	Win32_LRESULT result;
	if (handle(self, msg, wparam, lparam, &result)) return result;
	return win32::defWindowProcW(hwnd, msg, wparam, lparam);
}

// Translate one message into qbui events; true when it was answered with `result`, false to let Win32 answer.
fn bool handle(
	Win32Window* self,
	Win32_UINT msg,
	Win32_WPARAM wparam,
	Win32_LPARAM lparam,
	Win32_LRESULT* result
) @private {
	Win32* p = self.platform;
	switch (msg) {
		case shell::WM_DROPFILES:
			take_drop(self, (Win32_HANDLE)wparam);
			return true;
		case winapi::WM_COMMAND:
			// a menu sends 0 in the high word and no control
			if ((wparam >> 16) & 0xFFFF || lparam) return false;
			p.push({ .kind = MENU, .window = self.window_id, .menu = (ulong)(wparam & 0xFFFF) });
			return true;
		case win32::WM_CLOSE:
			p.push({ .kind = CLOSE, .window = self.window_id });
			return true;
		case win32::WM_SIZE:
			resized(self, (uint)(lparam & 0xFFFF), (uint)((lparam >> 16) & 0xFFFF));
			return true;
		case win32::WM_DPICHANGED:
			self.pixel_scale = (float)((wparam >> 16) & 0xFFFF) / winapi::USER_DEFAULT_SCREEN_DPI;
			Win32_RECT* suggested = (Win32_RECT*)lparam;
			win32::setWindowPos(
				self.hwnd,
				null,
				suggested.left,
				suggested.top,
				suggested.right - suggested.left,
				suggested.bottom - suggested.top,
				winapi::SWP_NOZORDER | winapi::SWP_NOACTIVATE
			);
			p.push({ .kind = RESIZE, .window = self.window_id });
			return true;
		case win32::WM_ENTERSIZEMOVE:
			self.sizing = true;
			return false;
		case win32::WM_EXITSIZEMOVE:
			self.sizing = false;
			return false;
		case win32::WM_PAINT:
			win32::Win32_PAINTSTRUCT paint;
			win32::beginPaint(self.hwnd, &paint);
			win32::endPaint(self.hwnd, &paint);
			p.push({ .kind = REDRAW, .window = self.window_id });
			return true;
		case winapi::WM_ERASEBKGND:
			*result = 1; // Vulkan paints every pixel
			return true;
		case winapi::WM_NCCALCSIZE:
			// a frameless window's client area covers the whole window, which keeps snapping and the shadow
			if (self.options.titlebar != NONE || !wparam) return false;
			// maximized, Windows makes the window larger than the monitor by its hidden frame; keep the client area on it
			if (win32::isZoomed(self.hwnd)) inset_by_frame(self, (Win32_RECT*)lparam);
			*result = 0;
			return true;
		case win32::WM_NCHITTEST:
			return hit_test(self, lparam, result);
		case winapi::WM_SETCURSOR:
			if ((lparam & 0xFFFF) != winapi::HTCLIENT) return false;
			win32::setCursor(self.relative ? null : cursor_handle(self.cursor));
			*result = 1;
			return true;
		case win32::WM_GETMINMAXINFO:
			limit_size(self, (MinMaxInfo*)lparam);
			return true;
		case winapi::WM_SETTINGCHANGE:
			p.theme_changed();
			return false;
		case win32::WM_MOUSEMOVE:
			if (self.relative) {
				relative_move(self, lparam);
			} else {
				p.push(pointer_event(self, POINTER_MOVE, lparam, 0, wparam));
			}
			return true;
		case win32::WM_LBUTTONDOWN: press(self, 1, lparam, wparam);
		case win32::WM_MBUTTONDOWN: press(self, 2, lparam, wparam);
		case win32::WM_RBUTTONDOWN: press(self, 3, lparam, wparam);
		case win32::WM_LBUTTONUP: release(self, 1, lparam, wparam);
		case win32::WM_MBUTTONUP: release(self, 2, lparam, wparam);
		case win32::WM_RBUTTONUP: release(self, 3, lparam, wparam);
		case win32::WM_MOUSEWHEEL:
		case win32::WM_MOUSEHWHEEL:
			float notches = (float)(short)((wparam >> 16) & 0xFFFF) / WHEEL_DELTA;
			Win32_POINT at = { (short)(lparam & 0xFFFF), (short)((lparam >> 16) & 0xFFFF) }; // screen pixels
			win32::screenToClient(self.hwnd, &at);
			Event e = {
				.kind = SCROLL,
				.window = self.window_id,
				.x = at.x / self.pixel_scale,
				.y = at.y / self.pixel_scale
			};
			// the wheel turned away from the user is positive, which scrolls up
			if (msg == win32::WM_MOUSEWHEEL) {
				e.dy = -notches * SCROLL_UNIT;
			} else {
				e.dx = notches * SCROLL_UNIT;
			}
			p.push(e);
		case win32::WM_KEYDOWN:
		case win32::WM_SYSKEYDOWN:
			Key key = key_of((CInt)wparam);
			if (key) {
				p.push(
					{
						.kind = KEY_DOWN,
						.window = self.window_id,
						.key = key,
						.mods = modifiers(),
						.repeat = (lparam & (1 << 30)) != 0
					}
				);
			}
			return msg == win32::WM_KEYDOWN; // Alt+F4 and the window menu come from Win32's answer
		case win32::WM_KEYUP:
		case win32::WM_SYSKEYUP:
			Key key = key_of((CInt)wparam);
			if (key) p.push({ .kind = KEY_UP, .window = self.window_id, .key = key, .mods = modifiers() });
			return msg == win32::WM_KEYUP;
		case win32::WM_CHAR:
			typed(self, (Char16)wparam);
		case win32::WM_SYSCHAR:
			return true; // without Win32's answer, which beeps for Alt+letter
		case imm::WM_IME_SETCONTEXT:
			// qbui draws the composition, so the input method shows only its candidates
			*result = win32::defWindowProcW(self.hwnd, msg, wparam, lparam & ~imm::ISC_SHOWUICOMPOSITIONWINDOW);
			return true;
		case imm::WM_IME_STARTCOMPOSITION:
			place_candidates(self);
			return true; // without the input method's own composition window
		case imm::WM_IME_COMPOSITION:
			composition_changed(self, lparam);
			return true; // the committed text came as TEXT, so no WM_CHAR follows
		case imm::WM_IME_ENDCOMPOSITION:
			end_composition(self);
			return false;
		default:
			return false;
	}
	*result = 0;
	return true;
}

fn void resized(Win32Window* self, uint width, uint height) @private {
	if (width == self.width && height == self.height) return;
	self.width = width;
	self.height = height;
	if (!width || !height) return; // minimized
	self.platform.push({ .kind = RESIZE, .window = self.window_id });
	// Win32 runs its own loop while the user resizes, so the app's loop gets no frame until it ends
	if (self.sizing && self.redraw) self.redraw(self.redraw_data);
}

fn void limit_size(Win32Window* self, MinMaxInfo* info) @private {
	WindowOptions* options = &self.options;
	if (!options.min_width && !options.min_height) return;
	Win32_SIZE outer = outer_size(
		self,
		(uint)(options.min_width * self.pixel_scale),
		(uint)(options.min_height * self.pixel_scale)
	);
	if (options.min_width) info.min_track_size.x = outer.cx;
	if (options.min_height) info.min_track_size.y = outer.cy;
}

// Shrink the proposed client area of a maximized frameless window by the resize frame Windows hides off the monitor.
fn void inset_by_frame(Win32Window* self, Win32_RECT* area) @private {
	Win32_UINT dpi = winapi::get_dpi_for_window(self.hwnd);
	CInt padding = winapi::get_system_metrics_for_dpi(win32::SM_CXPADDEDBORDER, dpi);
	CInt x = winapi::get_system_metrics_for_dpi(win32::SM_CXFRAME, dpi) + padding;
	CInt y = winapi::get_system_metrics_for_dpi(win32::SM_CYFRAME, dpi) + padding;
	area.left += x;
	area.right -= x;
	area.top += y;
	area.bottom -= y;
}

// What a point does for Win32: the edges of a resizable frameless window resize it, and the window's area function
// answers for the rest of the client area.
fn bool hit_test(Win32Window* self, Win32_LPARAM lparam, Win32_LRESULT* result) @private {
	Win32_POINT at = { (short)(lparam & 0xFFFF), (short)((lparam >> 16) & 0xFFFF) }; // screen pixels
	win32::screenToClient(self.hwnd, &at);
	if (at.x < 0 || at.y < 0 || at.x >= (int)self.width || at.y >= (int)self.height) return false;
	float x = at.x / self.pixel_scale;
	float y = at.y / self.pixel_scale;
	WindowArea area = NORMAL;
	bool resizable = self.options.titlebar == NONE && !self.options.fixed_size && !win32::isZoomed(self.hwnd);
	if (resizable) area = qbui::edge_area(self.size(), x, y);
	if (area == NORMAL && self.area) area = self.area(self.area_data, x, y);
	switch (area) {
		case NORMAL: return false;
		case DRAG: *result = winapi::HTCAPTION;
		case RESIZE_TOP_LEFT: *result = winapi::HTTOPLEFT;
		case RESIZE_TOP: *result = winapi::HTTOP;
		case RESIZE_TOP_RIGHT: *result = winapi::HTTOPRIGHT;
		case RESIZE_RIGHT: *result = winapi::HTRIGHT;
		case RESIZE_BOTTOM_RIGHT: *result = winapi::HTBOTTOMRIGHT;
		case RESIZE_BOTTOM: *result = winapi::HTBOTTOM;
		case RESIZE_BOTTOM_LEFT: *result = winapi::HTBOTTOMLEFT;
		case RESIZE_LEFT: *result = winapi::HTLEFT;
	}
	return true;
}

fn Event pointer_event(
	Win32Window* self,
	EventKind kind,
	Win32_LPARAM lparam,
	uint button,
	Win32_WPARAM wparam
) @private {
	float x = (short)(lparam & 0xFFFF) / self.pixel_scale;
	float y = (short)((lparam >> 16) & 0xFFFF) / self.pixel_scale;
	return { .kind = kind, .window = self.window_id, .x = x, .y = y, .button = button, .mods = modifiers() };
}

fn void press(Win32Window* self, uint button, Win32_LPARAM lparam, Win32_WPARAM wparam) @private {
	// clicks count up while presses of one button come fast and close together, as Win32's double click
	Win32_LONG time = winapi::get_message_time();
	int x = (short)(lparam & 0xFFFF);
	int y = (short)((lparam >> 16) & 0xFFFF);
	int slop = win32::getSystemMetrics(win32::SM_CXDOUBLECLK) / 2;
	bool again = button == self.last_press_button
		&& (Win32_UINT)(time - self.last_press_time) <= winapi::get_double_click_time()
		&& math::abs(
		x - self.last_press_x
	) <= slop && math::abs(y - self.last_press_y) <= slop;
	self.clicks = again ? self.clicks + 1 : 1;
	self.last_press_time = time;
	self.last_press_button = button;
	self.last_press_x = x;
	self.last_press_y = y;

	winapi::set_capture(self.hwnd); // the release comes here also outside the window
	Event e = pointer_event(self, POINTER_DOWN, lparam, button, wparam);
	e.clicks = self.clicks;
	self.platform.push(e);
}

fn void release(Win32Window* self, uint button, Win32_LPARAM lparam, Win32_WPARAM wparam) @private {
	if (!(wparam & (winapi::MK_LBUTTON | winapi::MK_MBUTTON | winapi::MK_RBUTTON))) winapi::release_capture();
	Event e = pointer_event(self, POINTER_UP, lparam, button, wparam);
	e.clicks = self.clicks;
	self.platform.push(e);
}

// A UTF-16 unit typed; characters outside the BMP come in two.
fn void typed(Win32Window* self, Char16 unit) @private {
	if (!self.text_input) return;
	if (unit >= 0xD800 && unit < 0xDC00) {
		self.high_surrogate = unit;
		return;
	}
	Char32 c = unit;
	if (unit >= 0xDC00 && unit < 0xE000) {
		if (!self.high_surrogate) return;
		c = 0x10000 + (((Char32)self.high_surrogate - 0xD800) << 10) + (unit - 0xDC00);
	}
	self.high_surrogate = 0;
	if (c < 0x20 || c == 0x7F) return; // Enter, Backspace and Tab come as keys
	char[4] utf8;
	sz length = conv::char32_to_utf8(c, &utf8) ?? 0;
	if (length) self.platform.push({ .kind = TEXT, .window = self.window_id, .text = (String)utf8[:length] });
}

<* The modifier keys held now, as Win32 saw them when the current message was posted. *>
fn Modifiers modifiers() {
	return {
		.shift = held(winapi::VK_SHIFT),
		.ctrl = held(winapi::VK_CONTROL),
		.alt = held(winapi::VK_MENU),
		.cmd = held(winapi::VK_LWIN) || held(winapi::VK_RWIN)
	};
}

macro bool held(CInt vk) @private => (win32::getKeyState(vk) & 0x8000) != 0;

<*
 qbui's key for the virtual key `vk`: the unshifted character for printable keys, 0 for keys qbui does not name.
*>
fn Key key_of(CInt vk) {
	switch (vk) {
		case winapi::VK_BACK: return Key.BACKSPACE;
		case winapi::VK_TAB: return Key.TAB;
		case winapi::VK_RETURN: return Key.ENTER;
		case winapi::VK_ESCAPE: return Key.ESCAPE;
		case winapi::VK_SPACE: return Key.SPACE;
		case winapi::VK_DELETE: return Key.DELETE;
		case winapi::VK_INSERT: return Key.INSERT;
		case winapi::VK_HOME: return Key.HOME;
		case winapi::VK_END: return Key.END;
		case winapi::VK_PRIOR: return Key.PAGE_UP;
		case winapi::VK_NEXT: return Key.PAGE_DOWN;
		case winapi::VK_LEFT: return Key.LEFT;
		case winapi::VK_RIGHT: return Key.RIGHT;
		case winapi::VK_UP: return Key.UP;
		case winapi::VK_DOWN: return Key.DOWN;
		case winapi::VK_F1..winapi::VK_F12: return (Key)(Key.F1 + (uint)(vk - winapi::VK_F1));
		case 'A'..'Z': return (Key)(vk - 'A' + 'a');
		case '0'..'9': return (Key)vk;
	}
	// punctuation as the layout types it without Shift; dead keys have the top bit set
	uint c = win32::mapVirtualKeyW((Win32_UINT)vk, winapi::MAPVK_VK_TO_CHAR) & 0x7FFFFFFF;
	return c >= 0x20 && c < 0x7F ? (Key)c : (Key)0;
}

<* Show `title` in the title bar. *>
fn void Win32Window.set_title(&self, String title) @dynamic {
	self.options.title.free(self.platform.allocator);
	self.options.title = title.copy(self.platform.allocator);
	show_title(self);
}

<* Show unsaved changes as `*` before the title, as Windows apps do. *>
fn void Win32Window.set_edited(&self, bool edited) @dynamic {
	self.edited = edited;
	show_title(self);
}

fn void show_title(Win32Window* self) @private {
	@pool() {
		String title = self.edited ? string::tformat("*%s", self.options.title) : self.options.title;
		win32::setWindowTextW(self.hwnd, (Win32_LPCWSTR)title.to_temp_wstring()!!);
	};
}
