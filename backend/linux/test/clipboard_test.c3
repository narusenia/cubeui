// The owner side runs in a section without @test, where functions may take parameters.
module cubeui_linux_clipboard_owner @feat(LINUX);
import std::math, cubeui_linux::x11;

const int SIZE = 600_000;
const int CHUNK = 100_000;
const int PROPERTY_DELETE = 1;

char[SIZE] sent_text;

// Another client that owns CLIPBOARD and hands its text over in chunks (INCR), as owners send large selections.
fn int serve_in_chunks(void* unused) {
	x11::Display* d = x11::open_display(null);
	defer x11::close_display(d);
	XWindow root = x11::root_window(d, x11::default_screen(d));
	XWindow owner = x11::create_window(d, root, 0, 0, 1, 1, 0, 0, x11::INPUT_ONLY, null, 0, null);
	Atom clipboard = x11::intern_atom(d, "CLIPBOARD", 0);
	Atom incr = x11::intern_atom(d, "INCR", 0);
	Atom utf8 = x11::intern_atom(d, "UTF8_STRING", 0);
	x11::set_selection_owner(d, clipboard, owner, x11::CURRENT_TIME);
	x11::flush(d);

	XEvent e;
	do {
		x11::next_event(d, &e);
	} while (e.type != x11::SELECTION_REQUEST);
	x11::XSelectionRequestEvent request = e.xselectionrequest;
	x11::select_input(d, request.requestor, x11::PROPERTY_CHANGE_MASK);
	CLong size = SIZE;
	x11::change_property(d, request.requestor, request.property, incr, 32, x11::PROP_MODE_REPLACE, &size, 1);
	XEvent reply = {
		.xselection = {
			.type = x11::SELECTION_NOTIFY,
			.requestor = request.requestor,
			.selection = request.selection,
			.target = request.target,
			.property = request.property,
			.time = request.time
		}
	};
	x11::send_event(d, request.requestor, 0, 0, &reply);
	x11::flush(d);

	// each deletion of the property asks for the next chunk; an empty one ends the transfer
	for (int at = 0;;) {
		do {
			x11::next_event(d, &e);
		} while (e.type != x11::PROPERTY_NOTIFY || e.xproperty.atom != request.property
			|| e.xproperty.state != PROPERTY_DELETE);
		int n = math::min(CHUNK, SIZE - at);
		x11::change_property(
			d,
			request.requestor,
			request.property,
			utf8,
			8,
			x11::PROP_MODE_REPLACE,
			(char*)&sent_text + at, // the last, empty chunk points past the end
			n
		);
		x11::flush(d);
		if (n == 0) break;
		at += n;
	}
	x11::destroy_window(d, owner);
	return 0;
}

module cubeui_linux_clipboard_test @test @feat(LINUX);
import std::os::env, std::thread, cubeui, cubeui_linux, cubeui_linux::x11, cubeui_linux_clipboard_owner;

// Needs an X server (a desktop, or Xvfb in CI); passes without a display.
fn void a_large_clipboard_arrives_in_chunks() {
	if (catch env::tget_var("DISPLAY")) return;
	foreach (i, &c : cubeui_linux_clipboard_owner::sent_text) *c = (char)('a' + i % 26);
	Xlib* platform = cubeui_linux::start(mem)!!;
	defer platform.close();
	Thread owner;
	owner.create(&cubeui_linux_clipboard_owner::serve_in_chunks, null)!!;
	defer (void)owner.join();
	for (int i = 0; i < 200 && !x11::get_selection_owner(platform.display, platform.atoms.clipboard); i++) {
		thread::sleep_ms(10);
	}

	String text = platform.clipboard(mem);
	defer text.free(mem);
	test::eq(text.len, cubeui_linux_clipboard_owner::SIZE);
	test::@check(
		text == (String)cubeui_linux_clipboard_owner::sent_text[..],
		"the text differs from what the owner sent"
	);
}
