// The drag source runs in a section without @test, where functions may take parameters.
module cubeui_linux_drop_source @feat(LINUX);
import cubeui_linux::x11;

const String URI_LIST = "# a comment\r\nfile:///tmp/a%20b.txt\r\nfile://host/tmp/c.txt\r\nhttp://example.com/d\r\n";

XWindow target; // set before the thread starts
bool finished_accepted;

// Another client that drags text/uri-list over `target`, drops it there and hands the list over when asked.
fn int drag_files(void* unused) {
	x11::Display* d = x11::open_display(null);
	defer x11::close_display(d);
	XWindow root = x11::root_window(d, x11::default_screen(d));
	XWindow source = x11::create_window(d, root, 0, 0, 1, 1, 0, 0, x11::INPUT_ONLY, null, 0, null);
	defer x11::destroy_window(d, source);
	Atom selection = x11::intern_atom(d, "XdndSelection", 0);
	Atom uri_list = x11::intern_atom(d, "text/uri-list", 0);
	x11::set_selection_owner(d, selection, source, x11::CURRENT_TIME);

	send(d, source, "XdndEnter", { (CLong)source, 5 << 24, (CLong)uri_list, 0, 0 });
	send(d, source, "XdndPosition", { (CLong)source, 0, 10 << 16 | 20, x11::CURRENT_TIME, 0 });
	XEvent e = wait_message(d, "XdndStatus");
	if (!(e.xclient.data[1] & 1)) return 1;
	send(d, source, "XdndDrop", { (CLong)source, 0, x11::CURRENT_TIME, 0, 0 });

	for (;;) {
		x11::next_event(d, &e);
		if (e.type == x11::SELECTION_REQUEST) {
			answer(d, &e.xselectionrequest);
		} else if (e.type == x11::CLIENT_MESSAGE && e.xclient.message_type == x11::intern_atom(d, "XdndFinished", 0)) {
			finished_accepted = (bool)(e.xclient.data[1] & 1);
			return 0;
		}
	}
}

fn void send(x11::Display* d, XWindow source, ZString message, CLong[5] data) {
	XEvent e = {
		.xclient = {
			.type = x11::CLIENT_MESSAGE,
			.window = target,
			.message_type = x11::intern_atom(d, message, 0),
			.format = 32,
			.data = data
		}
	};
	x11::send_event(d, target, 0, 0, &e);
	x11::flush(d);
}

fn XEvent wait_message(x11::Display* d, ZString message) {
	Atom type = x11::intern_atom(d, message, 0);
	XEvent e;
	do {
		x11::next_event(d, &e);
	} while (e.type != x11::CLIENT_MESSAGE || e.xclient.message_type != type);
	return e;
}

fn void answer(x11::Display* d, x11::XSelectionRequestEvent* request) {
	x11::change_property(
		d,
		request.requestor,
		request.property,
		request.target,
		8,
		x11::PROP_MODE_REPLACE,
		URI_LIST.ptr,
		(int)URI_LIST.len
	);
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
}

module cubeui_linux_drop_test @test @feat(LINUX);
import std::os::env, std::thread, std::collections::list, cubeui, cubeui_linux, cubeui_linux_drop_source;

fn void file_uris_become_decoded_paths() {
	String path = cubeui_linux::file_path("file:///tmp/a%20b%C3%A9.txt", tmem);
	test::eq(path, "/tmp/a bé.txt");
	test::eq(cubeui_linux::file_path("file://host/tmp/c.txt", tmem), "/tmp/c.txt");
	test::eq(cubeui_linux::file_path("http://example.com/d", tmem), "");
	test::eq(cubeui_linux::file_path("file:///bad%2", tmem), "");
	test::eq(cubeui_linux::file_path("file:///bad%zz", tmem), "");
}

// Needs an X server (a desktop, or Xvfb in CI) and a Vulkan driver; passes without a display.
fn void files_dropped_by_another_client_arrive_as_file_drops() {
	if (catch env::tget_var("DISPLAY")) return;
	Xlib* platform = cubeui_linux::start(mem)!!;
	defer platform.close();
	Surface window = platform.open_window({ .title = "drop", .width = 320, .height = 200 })!!;
	defer window.close();
	cubeui_linux_drop_source::target = platform.windows[0].window;
	Thread source;
	source.create(&cubeui_linux_drop_source::drag_files, null)!!;

	List{String} paths;
	paths.tinit();
	Event e;
	for (int i = 0; i < 200; i++) {
		if (!platform.next_event(&e, 10)) continue;
		if (e.kind == FILE_DROP) paths.push(e.text.tcopy());
		if (e.kind == FILE_DROP_END) break;
	}
	test::eq(source.join()!!, 0);
	test::@check(e.kind == FILE_DROP_END, "no FILE_DROP_END came");
	test::eq(paths.len(), 2);
	test::eq(paths[0], "/tmp/a b.txt");
	test::eq(paths[1], "/tmp/c.txt");
	test::@check(cubeui_linux_drop_source::finished_accepted, "XdndFinished did not accept the drop");
}
