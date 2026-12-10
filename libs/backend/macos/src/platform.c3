// qbui's Platform on AppKit: the application, its event loop, the clipboard and the system theme.
module qbui_macos;
import qbui, std::os::darwin::objc, std::os::macos, std::os::env, std::collections::list, std::math, libc, qbui_macos::logging;

<* Longest idle wait for an event, in milliseconds; how late a SIGINT or SIGTERM ends the app at most. *>
const int SIGNAL_POLL_MS = 250;

<* The subtype of the application-defined event that `wake` posts. *>
const short WAKE_SUBTYPE = 0x6375; // "cu"

// AppKit's values used here, from the AppKit headers.
const ushort KEY_EISU @private = 102; // kVK_JIS_Eisu
const ushort KEY_KANA @private = 104; // kVK_JIS_Kana
const ZString RUN_LOOP_DEFAULT_MODE @private = "kCFRunLoopDefaultMode";
const ZString PASTEBOARD_TYPE_STRING @private = "public.utf8-plain-text";

<* The AppKit Platform: the shared application, the Metal renderer every window shares, and the events not yet taken. *>
struct Mac (Platform) {
	Allocator allocator;
	ObjId app; // NSApp
	ObjId window_delegate; // one QbuiWindowDelegate for every window
	ObjId app_delegate; // NSApp does not retain its delegate
	ObjId external_device; // optional injected MTLDevice (unretained until Renderer.init)
	ObjId external_queue; // optional injected MTLCommandQueue (unretained until Renderer.init)
	Renderer renderer; // set up with the first window
	List{Event} queue; // translated events, taken from the front
	sz next; // index of the next event to take in `queue`
	List{String} texts; // copies of the queued events' text, freed once the queue is taken
	List{Chord} menu_chords; // of the app's menu items, which reach the focused element before the menu bar
	ulong last_window_id;
	bool quit_after_frame; // QBUI_QUIT_AFTER_FIRST_FRAME=1: smoke tests of the examples
	bool drawn;
}

// AppKit calls back into class methods with no way to pass the Platform; there is one per process.
Mac* platform @private;
// Set by the SIGINT and SIGTERM handler, read by next_event.
bool signalled @private;

<*
 Start the shared application and register the backend's Objective-C classes, in a new Mac allocated with
 `allocator`; `close` frees it. Optional `external_device` (`id<MTLDevice>`) and `external_queue`
 (`id<MTLCommandQueue>`) are adopted when the first window initializes Metal. Only one runs at a time.
*>
fn Mac*? start(Allocator allocator, void* external_device = null, void* external_queue = null) {
	if (platform) {
		logging::error("the macOS backend is already started");
		return METAL_FAILED~;
	}
	Mac* self = alloc::new(allocator, Mac);
	self.allocator = allocator;
	self.external_device = (ObjId)external_device;
	self.external_queue = (ObjId)external_queue;
	self.quit_after_frame = env::tget_var("QBUI_QUIT_AFTER_FIRST_FRAME") ?? "" == "1";
	self.queue.init(allocator);
	self.texts.init(allocator);
	self.menu_chords.init(allocator);
	platform = self;
	signalled = false;
	libc::signal(libc::SIGINT, &on_signal);
	libc::signal(libc::SIGTERM, &on_signal);

	void* pool = objc::pool_push();
	defer objc::pool_pop(pool);
	register_classes();
	self.app = objc::@class("NSApplication").send(ObjId, "sharedApplication");
	self.app.send_void("setActivationPolicy:", NSApplicationActivationPolicy.REGULAR);
	self.app_delegate = objc::@class("QbuiAppDelegate").send(ObjId, "new");
	self.app.send_void("setDelegate:", self.app_delegate);
	self.app.send_void("setMainMenu:", main_menu());
	self.app.send_void("finishLaunching");
	self.app.send_void("activateIgnoringOtherApps:", true);
	self.window_delegate = objc::@class("QbuiWindowDelegate").send(ObjId, "new");
	return self;
}

fn void on_signal(CInt signal) @private => signalled = true;

<* Release the renderer and free `self`. Close the windows first. *>
fn void Mac.close(&self) @dynamic {
	void* pool = objc::pool_push();
	defer objc::pool_pop(pool);
	self.renderer.free();
	self.window_delegate.release();
	self.app.send_void("setDelegate:", (ObjId)null);
	self.app_delegate.release();
	free_texts(self);
	self.queue.free();
	self.texts.free();
	self.menu_chords.free();
	platform = null;
	alloc::free(self.allocator, self);
}

<*
 Take the next event of any window; with `wait_ms`, block until one arrives, `wake` is called or the wait ends (at
 most SIGNAL_POLL_MS, to notice signals). False when there is none. With QBUI_QUIT_AFTER_FIRST_FRAME=1 in the
 environment, QUIT comes once a frame was drawn.
*>
fn bool Mac.next_event(&self, Event* event, long wait_ms) @dynamic {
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

// Hand AppKit's pending events to their windows, which queue them translated; the first one waits up to `wait_ms`.
fn void pump(Mac* self, long wait_ms) @private {
	void* pool = objc::pool_push();
	defer objc::pool_pop(pool);
	ObjClass date_class = objc::@class("NSDate");
	ObjId mode = objc_string(RUN_LOOP_DEFAULT_MODE);
	long wait = wait_ms < 0 || wait_ms > SIGNAL_POLL_MS ? SIGNAL_POLL_MS : wait_ms;
	ObjId until = wait ? date_class.send(ObjId, "dateWithTimeIntervalSinceNow:", wait / 1000.0)
		: date_class.send(ObjId, "distantPast");

	while (true) {
		ObjId e = self.app.send(
			ObjId,
			"nextEventMatchingMask:untilDate:inMode:dequeue:",
			ulong::max,
			until,
			mode,
			true
		);
		if (!e) return;
		ulong type = e.send(ulong, "type");
		if (type == NSEventType.APPLICATION_DEFINED && e.send(short, "subtype") == WAKE_SUBTYPE) {
			self.push({ .kind = NONE });
		} else if ((type == NSEventType.KEY_DOWN || type == NSEventType.KEY_UP) && is_input_source_key(e)) {
			self.app.send_void("sendEvent:", e); // AppKit switches the input source on its way to the view
		} else if (type == NSEventType.KEY_DOWN || type == NSEventType.KEY_UP) {
			ulong flags = type == NSEventType.KEY_DOWN ? e.send(ulong, "modifierFlags") : 0;
			bool command = (flags & NSEventModifierFlags.COMMAND) != 0;
			bool chord = (flags
				& (NSEventModifierFlags.COMMAND | NSEventModifierFlags.CONTROL | NSEventModifierFlags.OPTION))
				!= 0;
			// the app's own menu chords go to the app, which offers them to the focused element before the menu; other
			// shortcuts go to the menus first, such as Quit; one a menu takes is not a key for the app
			bool app_chord = chord && is_menu_chord(self.menu_chords.array_view(), e);
			if (chord && !app_chord && self.app.send(ObjId, "mainMenu").send(bool, "performKeyEquivalent:", e)) {
				until = date_class.send(ObjId, "distantPast");
				continue;
			}
			handle_key(e, type == NSEventType.KEY_DOWN);
			// AppKit would offer the event to the menu bar too, which runs the app's menu item a second time
			if (command && !app_chord) self.app.send_void("sendEvent:", e);
		} else {
			self.app.send_void("sendEvent:", e);
		}
		until = date_class.send(ObjId, "distantPast");
	}
}

// The JIS Eisu and Kana keys, which switch the input source.
fn bool is_input_source_key(ObjId e) @private {
	ushort code = e.send(ushort, "keyCode");
	return code == KEY_EISU || code == KEY_KANA;
}

<* Queue `event`, with its text copied until the queue is taken. *>
fn void Mac.push(&self, Event event) {
	if (event.text.len) {
		event.text = event.text.copy(self.allocator);
		self.texts.push(event.text);
	}
	self.queue.push(event);
}

fn void free_texts(Mac* self) @private {
	foreach (text : self.texts) alloc::free(self.allocator, text.ptr);
	self.texts.clear();
}

<* Post an application-defined event, which a waiting `next_event` returns as NONE; AppKit allows it from any thread. *>
fn void Mac.wake(&self) @dynamic {
	void* pool = objc::pool_push();
	defer objc::pool_pop(pool);
	ObjId e = objc::@class("NSEvent")
		.send(
			ObjId,
			"otherEventWithType:location:modifierFlags:timestamp:windowNumber:context:subtype:data1:data2:",
			NSEventType.APPLICATION_DEFINED,
			(NSPoint) { },
			(ulong)0,
			0.0,
			(long)0,
			(ObjId)null,
			WAKE_SUBTYPE,
			(long)0,
			(long)0
		);
	self.app.send_void("postEvent:atStart:", e, true);
}

<* Whether the application shows dark windows. *>
fn bool Mac.dark(&self) @dynamic {
	void* pool = objc::pool_push();
	defer objc::pool_pop(pool);
	ObjId[2] names = { objc_string("NSAppearanceNameAqua"), objc_string("NSAppearanceNameDarkAqua") };
	ObjId list = objc::@class("NSArray").send(ObjId, "arrayWithObjects:count:", (ObjId*)&names, (ulong)2);
	ObjId appearance = self.app.send(ObjId, "effectiveAppearance");
	ObjId best = appearance.send(ObjId, "bestMatchFromAppearancesWithNames:", list);
	return best && best.send(bool, "isEqualToString:", names[1]);
}

<* Put `text` on the general pasteboard. *>
fn void Mac.set_clipboard(&self, String text) @dynamic {
	void* pool = objc::pool_push();
	defer objc::pool_pop(pool);
	ObjId board = objc::@class("NSPasteboard").send(ObjId, "generalPasteboard");
	board.send(long, "clearContents");
	if (!board.send(bool, "setString:forType:", nsstring(text), objc_string(PASTEBOARD_TYPE_STRING))) {
		logging::warn("cannot set the clipboard");
	}
}

<* The text on the general pasteboard, copied into `allocator`. *>
fn String Mac.clipboard(&self, Allocator allocator) @dynamic {
	void* pool = objc::pool_push();
	defer objc::pool_pop(pool);
	ObjId board = objc::@class("NSPasteboard").send(ObjId, "generalPasteboard");
	return utf8(board.send(ObjId, "stringForType:", objc_string(PASTEBOARD_TYPE_STRING))).copy(allocator);
}

// The menu bar: the application menu with Quit, which asks the app to end through the delegate.
fn ObjId main_menu() @private {
	ObjId bar = objc::@class("NSMenu").send(ObjId, "new").send(ObjId, "autorelease");
	ObjId app_item = objc::@class("NSMenuItem").send(ObjId, "new").send(ObjId, "autorelease");
	bar.send_void("addItem:", app_item);
	ObjId app_menu = objc::@class("NSMenu").send(ObjId, "new").send(ObjId, "autorelease");
	ObjId quit = objc::@class("NSMenuItem").alloc()
		.send(
			ObjId,
			"initWithTitle:action:keyEquivalent:",
			objc_string("Quit"),
			objc::sel_registerName("terminate:"),
			objc_string("q")
		);
	app_menu.send_void("addItem:", quit.send(ObjId, "autorelease"));
	app_item.send_void("setSubmenu:", app_menu);
	return bar;
}

// Quit from the menu or the Dock asks the app to end instead of ending the process.
fn ulong should_terminate(ObjId self, ObjSel cmd, ObjId sender) @private {
	if (platform) platform.push({ .kind = QUIT });
	return NSApplicationTerminateReply.CANCEL;
}
