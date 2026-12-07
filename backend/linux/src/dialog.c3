// File dialogs through the desktop portal's FileChooser over the session bus, which shows the desktop's own dialog
// (GTK, KDE) and hands the chosen files over as file:// URIs in a Response signal.
module qbui_linux;
import qbui, std::collections::list, qbui_linux::dbus, qbui_linux::logging;

const ZString FILE_CHOOSER @private = "org.freedesktop.portal.FileChooser";
const ZString PORTAL_REQUEST @private = "org.freedesktop.portal.Request";
const ZString RESPONSES @private = "type='signal',interface='org.freedesktop.portal.Request',member='Response'";

<* Ask the desktop portal for files to open or a path to save to, and wait for the answer; none without a portal. *>
fn String[] XlibWindow.choose_files(&self, FileDialog dialog, Allocator allocator) @dynamic {
	Xlib* p = self.platform;
	if (!p.bus) {
		logging::warn("no session bus, so there is no file dialog");
		return { };
	}
	if (!p.watching_responses) dbus::bus_add_match(p.bus, RESPONSES, null); // once: the bus keeps each rule added
	p.watching_responses = true;
	dbus::Message* reply = ask_portal(self, dialog);
	if (!reply) return { };
	// temp memory lives until the caller's pool ends, so `allocator` may be tmem
	String request;
	dbus::MessageIter args;
	ZString path;
	if (dbus::message_iter_init(reply, &args) && dbus::message_iter_get_arg_type(&args) == dbus::TYPE_OBJECT_PATH) {
		dbus::message_iter_get_basic(&args, &path);
		request = path.str_view().tcopy();
	}
	dbus::message_unref(reply);
	if (!request.len) return { };
	return wait_for_files(p, request, allocator);
}

// Call OpenFile or SaveFile; the reply holds the path of the request whose Response brings the files.
fn dbus::Message* ask_portal(XlibWindow* self, FileDialog dialog) @private {
	Xlib* p = self.platform;
	bool save = dialog.kind == SAVE;
	dbus::Message* call = dbus::message_new_method_call(
		PORTAL,
		PORTAL_PATH,
		FILE_CHOOSER,
		save ? "SaveFile" : "OpenFile"
	);
	if (!call) return null;
	defer dbus::message_unref(call);
	@pool() {
		dbus::MessageIter args;
		dbus::message_iter_init_append(call, &args);
		ZString parent = string::tformat_zstr("x11:%x", (ulong)self.window);
		ZString title = (dialog.title.len ? dialog.title : save ? "Save" : "Open").zstr_tcopy();
		dbus::message_iter_append_basic(&args, dbus::TYPE_STRING, &parent);
		dbus::message_iter_append_basic(&args, dbus::TYPE_STRING, &title);
		append_options(&args, dialog);

		dbus::Error err;
		dbus::error_init(&err);
		dbus::Message* reply = dbus::connection_send_with_reply_and_block(p.bus, call, PORTAL_TIMEOUT_MS, &err);
		if (!reply) {
			logging::warn("the desktop portal has no file dialog: %s", err.message);
			dbus::error_free(&err);
		}
		return reply;
	};
}

// The options, an a{sv}: modal, multiple, directory, current_name, current_folder and filters.
fn void append_options(dbus::MessageIter* args, FileDialog dialog) @private {
	dbus::MessageIter options;
	dbus::message_iter_open_container(args, dbus::TYPE_ARRAY, "{sv}", &options);
	append_bool(&options, "modal", true);
	if (dialog.kind != SAVE) append_bool(&options, "multiple", dialog.multiple);
	if (dialog.kind == FOLDER) append_bool(&options, "directory", true);
	if (dialog.kind == SAVE && dialog.name.len) {
		dbus::MessageIter entry, value;
		open_entry(&options, "current_name", "s", &entry, &value);
		ZString name = dialog.name.zstr_tcopy();
		dbus::message_iter_append_basic(&value, dbus::TYPE_STRING, &name);
		close_entry(&options, &entry, &value);
	}
	if (dialog.directory.len) {
		// a path in bytes, ending in 0
		dbus::MessageIter entry, value, bytes;
		open_entry(&options, "current_folder", "ay", &entry, &value);
		dbus::message_iter_open_container(&value, dbus::TYPE_ARRAY, "y", &bytes);
		foreach (c : dialog.directory) dbus::message_iter_append_basic(&bytes, dbus::TYPE_BYTE, &c);
		char end = 0;
		dbus::message_iter_append_basic(&bytes, dbus::TYPE_BYTE, &end);
		dbus::message_iter_close_container(&value, &bytes);
		close_entry(&options, &entry, &value);
	}
	if (dialog.extensions.len) append_filter(&options, dialog.extensions);
	dbus::message_iter_close_container(args, &options);
}

// filters, a(sa(us)): one filter named "Files" of glob patterns (type 0), such as *.txt.
fn void append_filter(dbus::MessageIter* options, String[] extensions) @private {
	dbus::MessageIter entry, value, filters, filter, patterns;
	open_entry(options, "filters", "a(sa(us))", &entry, &value);
	dbus::message_iter_open_container(&value, dbus::TYPE_ARRAY, "(sa(us))", &filters);
	dbus::message_iter_open_container(&filters, dbus::TYPE_STRUCT, null, &filter);
	ZString name = "Files";
	dbus::message_iter_append_basic(&filter, dbus::TYPE_STRING, &name);
	dbus::message_iter_open_container(&filter, dbus::TYPE_ARRAY, "(us)", &patterns);
	foreach (extension : extensions) {
		dbus::MessageIter pattern;
		dbus::message_iter_open_container(&patterns, dbus::TYPE_STRUCT, null, &pattern);
		uint glob = 0;
		ZString text = string::tformat_zstr("*.%s", extension);
		dbus::message_iter_append_basic(&pattern, dbus::TYPE_UINT32, &glob);
		dbus::message_iter_append_basic(&pattern, dbus::TYPE_STRING, &text);
		dbus::message_iter_close_container(&patterns, &pattern);
	}
	dbus::message_iter_close_container(&filter, &patterns);
	dbus::message_iter_close_container(&filters, &filter);
	dbus::message_iter_close_container(&value, &filters);
	close_entry(options, &entry, &value);
}

fn void append_bool(dbus::MessageIter* options, ZString key, bool on) @private {
	dbus::MessageIter entry, value;
	open_entry(options, key, "b", &entry, &value);
	dbus::Bool flag = on ? 1 : 0;
	dbus::message_iter_append_basic(&value, dbus::TYPE_BOOLEAN, &flag);
	close_entry(options, &entry, &value);
}

fn void open_entry(
	dbus::MessageIter* options,
	ZString key,
	ZString signature,
	dbus::MessageIter* entry,
	dbus::MessageIter* value
) @private {
	dbus::message_iter_open_container(options, dbus::TYPE_DICT_ENTRY, null, entry);
	dbus::message_iter_append_basic(entry, dbus::TYPE_STRING, &key);
	dbus::message_iter_open_container(entry, dbus::TYPE_VARIANT, signature, value);
}

fn void close_entry(dbus::MessageIter* options, dbus::MessageIter* entry, dbus::MessageIter* value) @private {
	dbus::message_iter_close_container(entry, value);
	dbus::message_iter_close_container(options, entry);
}

// Read the bus until the Response of `request`, handling other messages as usual; the paths of its uris.
fn String[] wait_for_files(Xlib* self, String request, Allocator allocator) @private {
	// the Response may already be queued, read along with the reply that named the request
	do {
		for (dbus::Message* msg = dbus::connection_pop_message(
			self.bus
		); msg; msg = dbus::connection_pop_message(self.bus)) {
			defer dbus::message_unref(msg);
			if (dbus::message_is_signal(msg, PORTAL_SETTINGS, "SettingChanged")) {
				scheme_changed(self, msg);
				continue;
			}
			if (!dbus::message_is_signal(msg, PORTAL_REQUEST, "Response")) continue;
			ZString path = dbus::message_get_path(msg);
			if (!path || path.str_view() != request) continue;
			return response_files(msg, allocator);
		}
	} while (dbus::connection_read_write(self.bus, -1));
	logging::warn("the session bus closed while a file dialog was open");
	return { };
}

// Response (u response, a{sv} results): 0 when files were chosen, with their file:// URIs in results["uris"].
fn String[] response_files(dbus::Message* msg, Allocator allocator) @private {
	dbus::MessageIter args;
	if (!dbus::message_iter_init(msg, &args)) return { };
	uint response;
	dbus::message_iter_get_basic(&args, &response);
	if (response != 0 || !dbus::message_iter_next(&args)) return { };

	List{String} paths;
	paths.tinit();
	dbus::MessageIter results;
	dbus::message_iter_recurse(&args, &results);
	for (; dbus::message_iter_get_arg_type(&results) == dbus::TYPE_DICT_ENTRY; dbus::message_iter_next(&results)) {
		dbus::MessageIter entry, value, uris;
		dbus::message_iter_recurse(&results, &entry);
		ZString key;
		dbus::message_iter_get_basic(&entry, &key);
		if (key.str_view() != "uris" || !dbus::message_iter_next(&entry)) continue;
		dbus::message_iter_recurse(&entry, &value);
		if (dbus::message_iter_get_arg_type(&value) != dbus::TYPE_ARRAY) continue;
		dbus::message_iter_recurse(&value, &uris);
		for (; dbus::message_iter_get_arg_type(&uris) == dbus::TYPE_STRING; dbus::message_iter_next(&uris)) {
			ZString uri;
			dbus::message_iter_get_basic(&uris, &uri);
			String path = file_path(uri.str_view(), tmem);
			if (path.len) paths.push(path);
		}
	}
	String[] out = alloc::new_array(allocator, String, paths.len());
	foreach (i, path : paths) out[i] = path.copy(allocator);
	return out;
}
