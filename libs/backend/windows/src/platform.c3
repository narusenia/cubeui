// qbui's Platform on Win32: the message loop of the app's thread, the clipboard and the system theme, with the
// Vulkan renderer its windows share.
module qbui_windows @feat(WIN32);
import qbui, std::collections::list, std::os::env, std::os::win32, qbui_vulkan, qbui_vulkan::vk;
import qbui_windows::winapi, qbui_windows::logging;

// c3fmt off: c3fmt 0.3.4 does not know `excuse` and indents it
<* A Win32 call failed; the log says which. *>
excuse WIN32_FAILED;
// c3fmt on

<* The window class of every qbui window. *>
const String CLASS_NAME = "qbui";
<* The message `wake` posts to the helper window. *>
const Win32_UINT WM_WAKE = winapi::WM_APP + 1;

<* The app's windows, the queue of translated events and the renderer, on the thread that called `start`. *>
struct Win32 (Platform) {
	Allocator allocator;
	Win32_HINSTANCE instance;
	Win32_HWND helper; // message-only: receives `wake`
	List{Win32Window*} windows;
	Renderer renderer; // set up with the first window
	ExternalGpu* external_gpu; // the app's device the renderer draws on, if it gave one
	List{Event} queue; // translated events, taken from the front
	sz next; // index of the next event to take in `queue`
	List{String} texts; // copies of the queued events' text, freed once the queue is taken
	bool prefers_dark; // the apps theme in Settings is dark
	ulong last_window_id;
	bool quit_after_frame; // QBUI_QUIT_AFTER_FIRST_FRAME=1: smoke tests of the examples
	bool drawn;
	MenuItem[] menus; // the App's menu bar, which each window shows; owned by the App
}

<*
 Register qbui's window class and make the process aware of each monitor's pixel density, in a new Win32 allocated
 with `allocator`; `close` frees it. Fails, after logging why, when Win32 refuses.
*>
fn Win32*? start(Allocator allocator, ExternalGpu* external_gpu = null) {
	// per-monitor pixel density with scaled title bars; refused (and harmless) when a manifest already set it
	winapi::set_process_dpi_awareness_context(winapi::DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
	Win32* self = alloc::new(allocator, Win32);
	self.external_gpu = external_gpu;
	self.allocator = allocator;
	self.instance = (Win32_HINSTANCE)win32::getModuleHandleW(null);
	self.quit_after_frame = env::tget_var("QBUI_QUIT_AFTER_FIRST_FRAME") ?? "" == "1";
	self.windows.init(allocator);
	self.queue.init(allocator);
	self.texts.init(allocator);

	@pool() {
		Win32_LPCWSTR name = (Win32_LPCWSTR)CLASS_NAME.to_temp_wstring()!!;
		Win32_WNDCLASSEXW wc = {
			.cbSize = Win32_WNDCLASSEXW::size,
			.style = winapi::CS_OWNDC,
			.lpfnWndProc = &window_proc,
			.hInstance = self.instance,
			.hCursor = win32::loadCursorW(null, (Win32_LPCWSTR)(iptr)win32::IDC_ARROW),
			.lpszClassName = name
		};
		if (!win32::registerClassExW(&wc)) {
			logging::error("RegisterClassExW failed with error %d", win32::getLastError());
			alloc::free(allocator, self);
			return WIN32_FAILED~;
		}
		self.helper = win32::createWindowExW(
			0,
			name,
			name,
			0,
			0,
			0,
			0,
			0,
			winapi::HWND_MESSAGE,
			null,
			self.instance,
			null
		);
	};
	if (self.helper) {
		win32::setWindowLongPtrW(self.helper, win32::GWLP_USERDATA, (iptr)self);
		// its own procedure: the helper's data is the platform, not a window
		win32::setWindowLongPtrW(self.helper, win32::GWLP_WNDPROC, (iptr)&helper_proc);
	}
	self.prefers_dark = read_dark();
	logging::info("started; the apps theme is %s", self.prefers_dark ? "dark" : "light");
	return self;
}

<* Close every window, release the renderer and free the platform. *>
fn void Win32.close(&self) @dynamic {
	while (self.windows.len()) self.windows[^1].close();
	self.renderer.free();
	if (self.helper) win32::destroyWindow(self.helper);
	@pool() {
		win32::unregisterClassW((Win32_LPCWSTR)CLASS_NAME.to_temp_wstring()!!, self.instance);
	};
	free_texts(self);
	self.texts.free();
	self.queue.free();
	self.windows.free();
	alloc::free(self.allocator, self);
}

<* Set up the renderer the windows share, once. *>
fn void? Win32.init_renderer(&self) {
	if (self.renderer.device) return;
	ZString[2] instance_extensions = qbui_vulkan::WIN32_INSTANCE_EXTENSIONS;
	ZString[1] device_extensions = qbui_vulkan::PRESENT_DEVICE_EXTENSIONS;
	defer catch self.renderer.free();
	init_renderer(self, &instance_extensions, &device_extensions)!;
}

fn void? init_renderer(Win32* self, ZString[] instance_extensions, ZString[] device_extensions) @private {
	self.renderer.init(
		qbui_vulkan::PRESENT_FORMAT,
		vk::IMAGE_LAYOUT_PRESENT_SRC_KHR,
		instance_extensions,
		device_extensions,
		self.external_gpu
	)!;
	vk::load_presentation(self.renderer.instance)!;
	vk::load_win32_surface(self.renderer.instance)!;
}

<*
 Take the next event of any window; with `wait_ms`, block until one arrives, `wake` is called or the wait ends. False
 when there is none. With QBUI_QUIT_AFTER_FIRST_FRAME=1 in the environment, QUIT comes once a frame was drawn.
*>
fn bool Win32.next_event(&self, Event* event, long wait_ms) @dynamic {
	if (self.quit_after_frame && self.drawn) {
		self.quit_after_frame = false; // once, as a window that guards its closing keeps the app running
		*event = { .kind = QUIT };
		return true;
	}

	if (self.next == self.queue.len()) {
		self.queue.clear();
		self.next = 0;
		free_texts(self);
		pump(self, wait_ms);
	}
	if (self.next == self.queue.len()) return false;
	*event = self.queue[self.next++];
	return true;
}

// Dispatch the messages already posted; when they gave no event, wait up to `wait_ms` for more.
fn void pump(Win32* self, long wait_ms) @private {
	dispatch_pending();
	if (self.queue.len() || !wait_ms) return;

	Win32_DWORD wait = wait_ms < 0 ? winapi::INFINITE : (Win32_DWORD)wait_ms;
	win32::msgWaitForMultipleObjects(0, null, 0, wait, winapi::QS_ALLINPUT);
	dispatch_pending();
}

fn void dispatch_pending() @private {
	Win32_MSG msg;
	while (win32::peekMessageW(&msg, null, 0, 0, win32::PM_REMOVE)) {
		win32::translateMessage(&msg);
		win32::dispatchMessage(&msg);
	}
}

<* Queue `event`, with its text copied until the queue is taken. *>
fn void Win32.push(&self, Event event) {
	if (event.text.len) {
		event.text = event.text.copy(self.allocator);
		self.texts.push(event.text);
	}
	self.queue.push(event);
}

fn void free_texts(Win32* self) @private {
	foreach (text : self.texts) alloc::free(self.allocator, text.ptr);
	self.texts.clear();
}

// The helper window's messages: `wake` posts WM_WAKE to it.
fn Win32_LRESULT helper_proc(Win32_HWND hwnd, Win32_UINT msg, Win32_WPARAM wparam, Win32_LPARAM lparam) @private {
	Win32* self = (Win32*)win32::getWindowLongPtrW(hwnd, win32::GWLP_USERDATA);
	if (msg == WM_WAKE && self) {
		self.push({ .kind = NONE });
		return 0;
	}
	return win32::defWindowProcW(hwnd, msg, wparam, lparam);
}

<* Make a waiting `next_event` return NONE; safe from any thread, as it only posts a message. *>
fn void Win32.wake(&self) @dynamic {
	if (self.helper) win32::postMessageW(self.helper, WM_WAKE, 0, 0);
}

<* Whether Settings shows apps dark; followed while the app runs. *>
fn bool Win32.dark(&self) @dynamic => self.prefers_dark;

// The apps theme from the registry: AppsUseLightTheme is 0 when it is dark; light when the value is missing.
fn bool read_dark() @private => @pool() {
	Win32_DWORD light = 1;
	Win32_DWORD size = Win32_DWORD::size;
	win32::regGetValueW(
		winapi::HKEY_CURRENT_USER,
		(Win32_LPCWSTR)"Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize".to_temp_wstring()!!,
		(Win32_LPCWSTR)"AppsUseLightTheme".to_temp_wstring()!!,
		winapi::RRF_RT_REG_DWORD,
		null,
		&light,
		&size
	);
	return light == 0;
}

<* Read the apps theme again after Settings changed, and queue APPEARANCE when it went between light and dark. *>
fn void Win32.theme_changed(&self) {
	bool dark = read_dark();
	if (dark == self.prefers_dark) return;
	self.prefers_dark = dark;
	logging::debug("the apps theme changed to %s", dark ? "dark" : "light");
	foreach (w : self.windows) w.set_dark_frame(dark);
	self.push({ .kind = APPEARANCE });
}

<* Put `text` on the clipboard as Unicode text. *>
fn void Win32.set_clipboard(&self, String text) @dynamic {
	if (!win32::openClipboard(self.helper)) {
		logging::warn("cannot open the clipboard (error %d)", win32::getLastError());
		return;
	}
	defer win32::closeClipboard();
	win32::emptyClipboard();

	@pool() {
		Char16[] wide = text.to_temp_utf16() ?? { };
		Win32_HGLOBAL memory = win32::globalAlloc(winapi::GMEM_MOVEABLE, (wide.len + 1) * Char16::size);
		if (!memory) return;
		Char16* target = win32::globalLock(memory);
		mem::copy(target, wide.ptr, wide.len * Char16::size);
		target[wide.len] = 0;
		win32::globalUnlock(memory);
		// the clipboard owns the memory once it took it
		if (!win32::setClipboardData(winapi::CF_UNICODETEXT, memory)) win32::globalFree(memory);
	};
}

<* The text on the clipboard, copied into `allocator`; empty when there is none or it is not text. *>
fn String Win32.clipboard(&self, Allocator allocator) @dynamic {
	if (!win32::openClipboard(self.helper)) return "";
	defer win32::closeClipboard();
	Win32_HANDLE memory = win32::getClipboardData(winapi::CF_UNICODETEXT);
	if (!memory) return "";
	WString wide = (WString)win32::globalLock(memory);
	if (!wide) return "";
	defer win32::globalUnlock(memory);
	return string::from_wstring(allocator, wide) ?? "";
}

<* The window that `hwnd` belongs to; null for others, such as the helper. *>
fn Win32Window* Win32.window_of(&self, Win32_HWND hwnd) {
	foreach (w : self.windows) if (w.hwnd == hwnd) return w;
	return null;
}
