// qbui's Platform on X11: the display connection, its event loop, the input method, the clipboard and the Vulkan
// renderer every window shares.
module qbui_linux;
import qbui, std::os::env, std::collections::list, std::time, libc, qbui_vulkan, qbui_vulkan::vk;
import qbui_linux::x11, qbui_linux::dbus, qbui_linux::logging;

// c3fmt off: c3fmt 0.3.4 does not know `excuse` and indents it
<* An Xlib call failed; what and why were logged. *>
excuse X11_FAILED;
// c3fmt on

<* Longest idle wait for an event, in milliseconds; how late a SIGINT or SIGTERM ends the app at most. *>
const int SIGNAL_POLL_MS = 250;
<* Longest wait for another client to hand over the clipboard or dropped files, in milliseconds. *>
const int SELECTION_TIMEOUT_MS = 1000;

const CShort POLL_IN @private = 0x1;
const CInt LC_CTYPE @private = 0; // glibc
const CInt O_NONBLOCK @private = 0x800; // Linux

struct PollFd @private {
	CInt fd;
	CShort events;
	CShort revents;
}

extern fn CInt poll(PollFd* fds, CULong count, CInt timeout_ms) @cname("poll") @private;
extern fn ZString setlocale(CInt category, ZString locale) @cname("setlocale") @private;
extern fn CInt pipe2(CInt* fds, CInt flags) @cname("pipe2") @private;

<* Atoms the backend uses, interned once. *>
struct Atoms {
	Atom wm_protocols, wm_delete_window, net_wm_name, net_wm_state, net_wm_state_above, net_wm_moveresize;
	Atom net_wm_state_maximized_horz, net_wm_state_maximized_vert, motif_wm_hints, utf8_string;
	Atom clipboard, targets, text, incr, qbui_selection;
	Atom xdnd_aware, xdnd_enter, xdnd_position, xdnd_status, xdnd_leave, xdnd_drop, xdnd_finished;
	Atom xdnd_selection, xdnd_type_list, xdnd_action_copy, uri_list, resource_manager;
}

<* The Xlib Platform: the display, the shared renderer, the windows and the events not yet taken. *>
struct Xlib (Platform) {
	Allocator allocator;
	x11::Display* display;
	int screen;
	XWindow root;
	XWindow helper; // unmapped; owns the clipboard and receives what other clients send it
	Atoms atoms;
	Xim im; // null when no input method opened
	XimStyle im_style;
	float scale; // physical pixels per logical pixel, from Xft.dpi; follows its changes
	Renderer renderer; // set up with the first window
	ExternalGpu* external_gpu; // the app's device the renderer draws on, if it gave one
	List{XlibWindow*} windows;
	List{Event} queue; // translated events, taken from the front
	sz next; // index of the next event to take in `queue`
	List{String} texts; // copies of the queued events' text, freed once the queue is taken
	CInt[2] wake_pipe; // `wake` writes a byte to [1]; the loop polls [0]
	dbus::Connection* bus; // the session bus, for the desktop portal's color scheme; null without one
	bool watching_responses; // the bus passes the portal's Response signals on, for file dialogs
	CInt bus_fd; // -1 without a bus
	bool prefers_dark; // the portal's color scheme prefers dark
	ulong last_window_id;
	String clip; // what this app put on the clipboard, while it owns it
	XCursor[Cursor::values.len] cursors; // made on first use
	XCursor blank; // an empty cursor that hides the pointer while it is relative; made on first use
	bool quit_after_frame; // QBUI_QUIT_AFTER_FIRST_FRAME=1: smoke tests of the examples
	bool drawn;
}

// Set by the SIGINT and SIGTERM handler, read by next_event.
bool signalled @private;

<*
 Connect to the X server named by DISPLAY and open the input method, in a new Xlib allocated with `allocator`;
 `close` frees it. Sets LC_CTYPE from the environment (C.UTF-8 when X does not support it), so the input method talks
 UTF-8. Fails, after logging why, when libX11 or the display is missing.
*>
fn Xlib*? start(Allocator allocator, ExternalGpu* external_gpu = null) {
	x11::load()!;
	x11::Display* display = x11::open_display(null);
	if (!display) {
		logging::error("cannot open the X display \"%s\"", env::tget_var("DISPLAY") ?? "");
		return X11_FAILED~;
	}

	Xlib* self = alloc::new(allocator, Xlib);
	self.external_gpu = external_gpu;
	self.allocator = allocator;
	self.display = display;
	self.screen = x11::default_screen(display);
	self.root = x11::root_window(display, self.screen);
	self.quit_after_frame = env::tget_var("QBUI_QUIT_AFTER_FIRST_FRAME") ?? "" == "1";
	self.windows.init(allocator);
	self.queue.init(allocator);
	self.texts.init(allocator);
	// non-blocking: a full pipe already wakes the loop, so `wake` drops the byte instead of blocking its thread
	if (pipe2(&self.wake_pipe, O_NONBLOCK) != 0) self.wake_pipe = { -1, -1 };
	x11::set_error_handler(&on_x_error);
	intern_atoms(self);
	self.scale = read_scale(self);
	// desktops change Xft.dpi in the root window's resources while apps run
	x11::select_input(display, self.root, x11::PROPERTY_CHANGE_MASK);
	self.helper = x11::create_window(display, self.root, 0, 0, 1, 1, 0, 0, x11::INPUT_ONLY, null, 0, null);
	// a large clipboard comes in chunks, each announced by a change of the helper's property
	x11::select_input(display, self.helper, x11::PROPERTY_CHANGE_MASK);
	x11::xkb_set_detectable_auto_repeat(display, 1, null);
	open_input_method(self);
	self.bus_fd = -1;
	watch_appearance(self);

	signalled = false;
	libc::signal(libc::SIGINT, &on_signal);
	libc::signal(libc::SIGTERM, &on_signal);
	logging::info("connected to the X display at pixel density %.2f", self.scale);
	return self;
}

fn void on_signal(CInt signal) @private => signalled = true;

// Xlib exits the process on errors without a handler; a failed request is logged instead.
fn CInt on_x_error(x11::Display* display, x11::XErrorEvent* e) @private {
	logging::warn("X error %d on request %d", e.error_code, e.request_code);
	return 0;
}

fn void intern_atoms(Xlib* self) @private {
	x11::Display* d = self.display;
	self.atoms = {
		.wm_protocols = x11::intern_atom(d, "WM_PROTOCOLS", 0),
		.wm_delete_window = x11::intern_atom(d, "WM_DELETE_WINDOW", 0),
		.net_wm_name = x11::intern_atom(d, "_NET_WM_NAME", 0),
		.net_wm_state = x11::intern_atom(d, "_NET_WM_STATE", 0),
		.net_wm_state_above = x11::intern_atom(d, "_NET_WM_STATE_ABOVE", 0),
		.net_wm_moveresize = x11::intern_atom(d, "_NET_WM_MOVERESIZE", 0),
		.net_wm_state_maximized_horz = x11::intern_atom(d, "_NET_WM_STATE_MAXIMIZED_HORZ", 0),
		.net_wm_state_maximized_vert = x11::intern_atom(d, "_NET_WM_STATE_MAXIMIZED_VERT", 0),
		.motif_wm_hints = x11::intern_atom(d, "_MOTIF_WM_HINTS", 0),
		.utf8_string = x11::intern_atom(d, "UTF8_STRING", 0),
		.clipboard = x11::intern_atom(d, "CLIPBOARD", 0),
		.targets = x11::intern_atom(d, "TARGETS", 0),
		.text = x11::intern_atom(d, "TEXT", 0),
		.incr = x11::intern_atom(d, "INCR", 0),
		.qbui_selection = x11::intern_atom(d, "QBUI_SELECTION", 0),
		.xdnd_aware = x11::intern_atom(d, "XdndAware", 0),
		.xdnd_enter = x11::intern_atom(d, "XdndEnter", 0),
		.xdnd_position = x11::intern_atom(d, "XdndPosition", 0),
		.xdnd_status = x11::intern_atom(d, "XdndStatus", 0),
		.xdnd_leave = x11::intern_atom(d, "XdndLeave", 0),
		.xdnd_drop = x11::intern_atom(d, "XdndDrop", 0),
		.xdnd_finished = x11::intern_atom(d, "XdndFinished", 0),
		.xdnd_selection = x11::intern_atom(d, "XdndSelection", 0),
		.xdnd_type_list = x11::intern_atom(d, "XdndTypeList", 0),
		.xdnd_action_copy = x11::intern_atom(d, "XdndActionCopy", 0),
		.uri_list = x11::intern_atom(d, "text/uri-list", 0),
		.resource_manager = x11::intern_atom(d, "RESOURCE_MANAGER", 0)
	};
}

<* Xft.dpi / 96 from X resources text, as desktops set it for HiDPI screens; 1 when it is not set. *>
fn float dpi_scale(String resources) => @pool() {
	sz at = resources.index_of("Xft.dpi:") ?? -1;
	if (at < 0) return 1;
	double dpi = resources[at + 8..].trim().tsplit("\n")[0].trim().to_double() ?? 96;
	return dpi >= 48 ? (float)(dpi / 96) : 1;
}

// The scale from the RESOURCE_MANAGER property of the root window, which xrdb and desktops write.
fn float read_scale(Xlib* self) @private {
	Atom type;
	int format;
	CULong count;
	CULong after;
	char* data;
	x11::get_window_property(
		self.display,
		self.root,
		self.atoms.resource_manager,
		0,
		CLong::max / 4,
		0,
		x11::XA_STRING,
		&type,
		&format,
		&count,
		&after,
		&data
	);
	if (!data) return 1;
	defer x11::free(data);
	return dpi_scale((String)data[:count]);
}

// After Xft.dpi changed, the windows keep their pixel size, so their logical size changes.
fn void resources_changed(Xlib* self) @private {
	float scale = read_scale(self);
	if (scale == self.scale) return;
	logging::debug("the pixel density changed from %.2f to %.2f", self.scale, scale);
	self.scale = scale;
	foreach (w : self.windows) self.push({ .kind = RESIZE, .window = w.window_id });
}

<* Release the renderer, the input method and the connection, and free `self`. Close the windows first. *>
fn void Xlib.close(&self) @dynamic {
	self.renderer.free();
	foreach (cursor : self.cursors) if (cursor) x11::free_cursor(self.display, cursor);
	if (self.blank) x11::free_cursor(self.display, self.blank);
	if (self.im) x11::close_im(self.im);
	x11::destroy_window(self.display, self.helper);
	x11::close_display(self.display);
	close_bus(self);
	foreach (fd : self.wake_pipe) if (fd >= 0) libc::close(fd);
	if (self.clip.len) self.clip.free(self.allocator);
	free_texts(self);
	self.queue.free();
	self.texts.free();
	self.windows.free();
	alloc::free(self.allocator, self);
}

<*
 Set up the renderer with the presentation extensions, once, before the first window's surface is made. Fails, after
 logging why, when Vulkan is missing or refuses.
*>
fn void? Xlib.init_renderer(&self) {
	if (self.renderer.device) return;
	ZString[2] instance_extensions = qbui_vulkan::XLIB_INSTANCE_EXTENSIONS;
	ZString[1] device_extensions = qbui_vulkan::PRESENT_DEVICE_EXTENSIONS;
	defer catch self.renderer.free();
	init_renderer(self, &instance_extensions, &device_extensions)!;
}

fn void? init_renderer(Xlib* self, ZString[] instance_extensions, ZString[] device_extensions) @private {
	self.renderer.init(
		qbui_vulkan::PRESENT_FORMAT,
		vk::IMAGE_LAYOUT_PRESENT_SRC_KHR,
		instance_extensions,
		device_extensions,
		self.external_gpu
	)!;
	vk::load_presentation(self.renderer.instance)!;
	vk::load_xlib_surface(self.renderer.instance)!;
}

<*
 Take the next event of any window; with `wait_ms`, block until one arrives, `wake` is called or the wait ends (at
 most SIGNAL_POLL_MS, to notice signals). False when there is none. With QBUI_QUIT_AFTER_FIRST_FRAME=1 in the
 environment, QUIT comes once a frame was drawn.
*>
fn bool Xlib.next_event(&self, Event* event, long wait_ms) @dynamic {
	if (signalled || (self.quit_after_frame && self.drawn)) {
		// once: a window that guards its closing keeps the app running, and asks again only on the next signal
		signalled = false;
		self.quit_after_frame = false;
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

// Translate the X events already received; when there are none, wait up to `wait_ms` for more or a wake.
fn void pump(Xlib* self, long wait_ms) @private {
	read_bus(self);
	dispatch_pending(self);
	if (self.queue.len() || !wait_ms) return;

	x11::flush(self.display);
	// poll skips the negative descriptors of a missing pipe or bus
	PollFd[3] fds = {
		{ .fd = x11::connection_number(self.display), .events = POLL_IN },
		{ .fd = self.wake_pipe[0], .events = POLL_IN },
		{ .fd = self.bus_fd, .events = POLL_IN }
	};
	long wait = wait_ms < 0 || wait_ms > SIGNAL_POLL_MS ? SIGNAL_POLL_MS : wait_ms;
	poll(&fds, fds.len, (CInt)wait);
	if (fds[1].revents & POLL_IN) {
		char[64] drained;
		while (libc::read(self.wake_pipe[0], &drained, drained.len) > 0) {
		}
		self.push({ .kind = NONE });
	}
	read_bus(self);
	dispatch_pending(self);
}

fn void dispatch_pending(Xlib* self) @private {
	while (x11::pending(self.display)) {
		XEvent e;
		x11::next_event(self.display, &e);
		dispatch(self, &e);
	}
}

<* Queue `event`, with its text copied until the queue is taken. *>
fn void Xlib.push(&self, Event event) {
	if (event.text.len) {
		event.text = event.text.copy(self.allocator);
		self.texts.push(event.text);
	}
	self.queue.push(event);
}

fn void free_texts(Xlib* self) @private {
	foreach (text : self.texts) alloc::free(self.allocator, text.ptr);
	self.texts.clear();
}

<* The window that X window `window` belongs to; null for others. *>
fn XlibWindow* Xlib.window_of(&self, XWindow window) {
	foreach (w : self.windows) if (w.window == window) return w;
	return null;
}

<* Make a waiting `next_event` return NONE; safe from any thread, as it only writes to a pipe. *>
fn void Xlib.wake(&self) @dynamic {
	char byte = 1;
	if (self.wake_pipe[1] >= 0) libc::write(self.wake_pipe[1], &byte, 1);
}

<* Whether the desktop portal's color scheme prefers dark; false without a session bus or portal. *>
fn bool Xlib.dark(&self) @dynamic => self.prefers_dark;

<* Own the CLIPBOARD selection with `text`, which other clients then ask the helper window for. *>
fn void Xlib.set_clipboard(&self, String text) @dynamic {
	if (self.clip.len) self.clip.free(self.allocator);
	self.clip = text.copy(self.allocator);
	x11::set_selection_owner(self.display, self.atoms.clipboard, self.helper, x11::CURRENT_TIME);
	if (x11::get_selection_owner(self.display, self.atoms.clipboard) != self.helper) {
		logging::warn("cannot set the clipboard");
	}
}

<*
 The text on the CLIPBOARD selection as UTF-8, copied into `allocator`: this app's own, or what its owner hands over
 within SELECTION_TIMEOUT_MS; empty when there is none.
*>
fn String Xlib.clipboard(&self, Allocator allocator) @dynamic {
	XWindow owner = x11::get_selection_owner(self.display, self.atoms.clipboard);
	if (owner == self.helper) return self.clip.copy(allocator);
	if (!owner) return "";
	return convert_selection(self, self.atoms.clipboard, self.atoms.utf8_string, x11::CURRENT_TIME, allocator);
}

<*
 The text that the owner of `selection` hands over as `target` within SELECTION_TIMEOUT_MS, copied into `allocator`;
 empty when it does not.
*>
fn String convert_selection(Xlib* self, Atom selection, Atom target, x11::Time time, Allocator allocator) @private {
	Atom property = self.atoms.qbui_selection;
	// an answer that came after an earlier request gave up is not this one's
	XEvent stale;
	while (x11::check_typed_window_event(self.display, self.helper, x11::SELECTION_NOTIFY, &stale)) {
	}
	x11::convert_selection(self.display, selection, target, property, self.helper, time);
	x11::flush(self.display);
	XEvent e;
	if (!wait_for(self, x11::SELECTION_NOTIFY, &e)) return "";
	if (!e.xselection.property) return "";
	// changes of the property so far came before the answer; a chunked transfer waits for the ones after it
	while (x11::check_typed_window_event(self.display, self.helper, x11::PROPERTY_NOTIFY, &e)) {
	}
	return read_property(self, property, allocator);
}

// Take the next `type` event of the helper window into `e`; false after SELECTION_TIMEOUT_MS without one.
fn bool wait_for(Xlib* self, int type, XEvent* e) @private {
	// other events wake the poll too, so the time is measured, not counted in polls
	Clock start = clock::now();
	while (!x11::check_typed_window_event(self.display, self.helper, type, e)) {
		long left = SELECTION_TIMEOUT_MS - start.to_now().to_ms();
		if (left <= 0) {
			logging::warn("the selection owner did not answer within %d ms", SELECTION_TIMEOUT_MS);
			return false;
		}
		PollFd fd = { .fd = x11::connection_number(self.display), .events = POLL_IN };
		poll(&fd, 1, (CInt)min(left, 20));
	}
	return true;
}

// The helper window's `property` as text copied into `allocator`, or empty when it holds no text.
fn String read_property(Xlib* self, Atom property, Allocator allocator) @private {
	Atom type;
	int format;
	char[] data = take_property(self, property, &type, &format);
	defer if (data.ptr) x11::free(data.ptr);
	if (type == self.atoms.incr) return read_chunks(self, property, allocator);
	if (!is_text(self, type, format)) return "";
	return ((String)data).copy(allocator);
}

<*
 The text an owner sends in chunks (the INCR protocol), copied into `allocator`: each new value of `property` is the
 next chunk and an empty one ends it. Deleting the property, which reading does, asks for the next chunk.
*>
fn String read_chunks(Xlib* self, Atom property, Allocator allocator) @private {
	// on the heap, not in a pool: `allocator` may be `tmem`, which a pool here would rewind under the result
	DString text;
	text.init(mem);
	defer text.free();
	while (true) {
		XEvent e;
		if (!wait_for(self, x11::PROPERTY_NOTIFY, &e)) return "";
		if (e.xproperty.atom != property || e.xproperty.state != x11::PROPERTY_NEW_VALUE) continue;
		Atom type;
		int format;
		char[] chunk = take_property(self, property, &type, &format);
		defer if (chunk.ptr) x11::free(chunk.ptr);
		if (!chunk.len) return text.copy_str(allocator);
		if (!is_text(self, type, format)) return "";
		text.append_bytes(chunk);
	}
}

// The helper window's `property`, deleted as it is read, with its type and format; the bytes are freed with x11::free.
fn char[] take_property(Xlib* self, Atom property, Atom* type, int* format) @private {
	CULong count;
	CULong after;
	char* data;
	x11::get_window_property(
		self.display,
		self.helper,
		property,
		0,
		CLong::max / 4,
		1,
		x11::ANY_PROPERTY_TYPE,
		type,
		format,
		&count,
		&after,
		&data
	);
	return data ? data[:count] : (char[]) { };
}

fn bool is_text(Xlib* self, Atom type, int format) @private {
	return format == 8 && (type == self.atoms.utf8_string || type == x11::XA_STRING || type == self.atoms.uri_list);
}

// Answer another client's request for the clipboard this app owns: its text as UTF-8, or the targets it offers.
fn void answer_selection(Xlib* self, x11::XSelectionRequestEvent* request) @private {
	XEvent reply = {
		.xselection = {
			.type = x11::SELECTION_NOTIFY,
			.display = request.display,
			.requestor = request.requestor,
			.selection = request.selection,
			.target = request.target,
			.property = request.property ?: request.target,
			.time = request.time
		}
	};
	Atoms* atoms = &self.atoms;
	XWindow to = request.requestor;
	Atom property = reply.xselection.property;
	if (request.target == atoms.targets) {
		Atom[4] targets = { atoms.targets, atoms.utf8_string, atoms.text, x11::XA_STRING };
		x11::change_property(self.display, to, property, x11::XA_ATOM, 32, x11::PROP_MODE_REPLACE, &targets, 4);
	} else if (request.target == atoms.utf8_string || request.target == atoms.text
		|| request.target == x11::XA_STRING) {
		Atom type = request.target == x11::XA_STRING ? x11::XA_STRING : atoms.utf8_string;
		x11::change_property(
			self.display,
			to,
			property,
			type,
			8,
			x11::PROP_MODE_REPLACE,
			self.clip.ptr,
			(int)self.clip.len
		);
	} else {
		reply.xselection.property = 0;
	}
	x11::send_event(self.display, to, 0, 0, &reply);
}

// Hand `e` to the input method first, then translate it for the window it belongs to.
fn void dispatch(Xlib* self, XEvent* e) @private {
	if (x11::filter_event(e, 0)) return;
	if (e.xany.window == self.helper) {
		switch (e.type) {
			case x11::SELECTION_REQUEST: answer_selection(self, &e.xselectionrequest);
			case x11::SELECTION_CLEAR:
				if (self.clip.len) self.clip.free(self.allocator);
				self.clip = "";
		}
		return;
	}
	if (e.xany.window == self.root) {
		if (e.type == x11::PROPERTY_NOTIFY && e.xproperty.atom == self.atoms.resource_manager) resources_changed(self);
		return;
	}
	XlibWindow* w = self.window_of(e.xany.window);
	if (w) w.handle(e);
}

fn MenuSupport Xlib.set_menu_bar(&self, MenuItem[] menus) @dynamic => NONE;
