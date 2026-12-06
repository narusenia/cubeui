// Files dropped from other X clients: the target side of the XDND protocol (version 5), which hands the dropped
// files over as a text/uri-list selection.
module cubeui_linux;
import cubeui, std::collections::list, cubeui_linux::x11;

<* The XDND version the windows announce. *>
const CLong XDND_VERSION = 5;

<* Announce on the window that it takes XDND drops. *>
fn void announce_drops(XlibWindow* self) {
	Xlib* p = self.platform;
	CLong version = XDND_VERSION;
	x11::change_property(
		p.display,
		self.window,
		p.atoms.xdnd_aware,
		x11::XA_ATOM,
		32,
		x11::PROP_MODE_REPLACE,
		&version,
		1
	);
}

<* Answer the XDND client message `e`; false when it is not one. *>
fn bool handle_xdnd(XlibWindow* self, x11::XClientMessageEvent* e) {
	Atoms* atoms = &self.platform.atoms;
	XWindow source = (XWindow)e.data[0];
	Atom type = e.message_type;
	if (type == atoms.xdnd_enter) {
		self.drag_source = source;
		self.drag_files = offers_files(self, e);
	} else if (type == atoms.xdnd_position) {
		if (source != self.drag_source) return true;
		Xlib* p = self.platform;
		XWindow child;
		int x = (int)(e.data[2] >> 16 & 0xFFFF);
		int y = (int)(e.data[2] & 0xFFFF);
		x11::translate_coordinates(p.display, p.root, self.window, x, y, &self.drag_x, &self.drag_y, &child);
		CLong action = self.drag_files ? (CLong)atoms.xdnd_action_copy : 0;
		send_xdnd(self, atoms.xdnd_status, { (CLong)self.window, self.drag_files ? 1 : 0, 0, 0, action });
	} else if (type == atoms.xdnd_leave) {
		self.drag_source = 0;
	} else if (type == atoms.xdnd_drop) {
		if (source != self.drag_source) return true;
		bool taken = self.drag_files && take_files(self, (Time)e.data[2]);
		CLong action = taken ? (CLong)atoms.xdnd_action_copy : 0;
		send_xdnd(self, atoms.xdnd_finished, { (CLong)self.window, taken ? 1 : 0, action, 0, 0 });
		self.drag_source = 0;
	} else {
		return false;
	}
	return true;
}

// Whether the source of XdndEnter `e` offers text/uri-list: among the three types it names, or in its XdndTypeList.
fn bool offers_files(XlibWindow* self, x11::XClientMessageEvent* e) @private {
	Xlib* p = self.platform;
	if (!(e.data[1] & 1)) {
		foreach (type : e.data[2..4]) if ((Atom)type == p.atoms.uri_list) return true;
		return false;
	}
	Atom type;
	int format;
	CULong count;
	CULong after;
	char* data;
	x11::get_window_property(
		p.display,
		(XWindow)e.data[0],
		p.atoms.xdnd_type_list,
		0,
		CLong::max / 4,
		0,
		x11::XA_ATOM,
		&type,
		&format,
		&count,
		&after,
		&data
	);
	if (!data) return false;
	defer x11::free(data);
	if (format != 32) return false;
	foreach (atom : ((Atom*)data)[:count]) if (atom == p.atoms.uri_list) return true;
	return false;
}

// Ask the source for the dropped files and queue them as FILE_DROP events and a FILE_DROP_END; false without files.
fn bool take_files(XlibWindow* self, Time time) @private {
	Xlib* p = self.platform;
	float x = self.drag_x / p.scale;
	float y = self.drag_y / p.scale;
	bool taken;
	@pool() {
		String list = convert_selection(p, p.atoms.xdnd_selection, p.atoms.uri_list, time, tmem);
		foreach (line : list.tsplit("\n")) {
			String path = file_path(line.trim(), tmem);
			if (!path.len) continue;
			p.push({ .kind = FILE_DROP, .window = self.window_id, .x = x, .y = y, .text = path });
			taken = true;
		}
	};
	if (taken) p.push({ .kind = FILE_DROP_END, .window = self.window_id, .x = x, .y = y });
	return taken;
}

<*
 The path of `uri`, a line of a text/uri-list, with its %XX escapes decoded into `allocator`; empty for comments, other
 schemes and broken escapes.
*>
fn String file_path(String uri, Allocator allocator) {
	if (!uri.starts_with("file://")) return "";
	String rest = uri[7..];
	sz? slash = rest.index_of_char('/'); // after the host name, which may be empty
	if (catch slash) return "";
	rest = rest[slash..];
	DString path;
	path.init(allocator, rest.len);
	defer path.free();
	for (sz i = 0; i < rest.len; i++) {
		char c = rest[i];
		if (c == '%') {
			if (i + 2 >= rest.len) return "";
			char? byte = rest[i + 1:2].to_char(16);
			if (catch byte) return "";
			c = byte;
			i += 2;
		}
		path.append_char(c);
	}
	return path.copy_str(allocator);
}

fn void send_xdnd(XlibWindow* self, Atom message, CLong[5] data) @private {
	Xlib* p = self.platform;
	XEvent e = {
		.xclient = {
			.type = x11::CLIENT_MESSAGE,
			.window = self.drag_source,
			.message_type = message,
			.format = 32,
			.data = data
		}
	};
	x11::send_event(p.display, self.drag_source, 0, 0, &e);
	x11::flush(p.display);
}
