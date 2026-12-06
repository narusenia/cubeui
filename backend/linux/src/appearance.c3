// Light or dark from the desktop portal's org.freedesktop.appearance color-scheme: read over the session bus when the
// backend starts, then followed through the portal's SettingChanged signal.
module cubeui_linux;
import cubeui, cubeui_linux::dbus, cubeui_linux::logging;

const ZString PORTAL @private = "org.freedesktop.portal.Desktop";
const ZString PORTAL_PATH @private = "/org/freedesktop/portal/desktop";
const ZString PORTAL_SETTINGS @private = "org.freedesktop.portal.Settings";
const ZString SCHEME_CHANGES @private = "type='signal',interface='org.freedesktop.portal.Settings',"
	"member='SettingChanged',arg0='org.freedesktop.appearance',arg1='color-scheme'";
const uint PREFER_DARK @private = 1; // 0 is no preference, 2 prefers light
// the portal may be started on demand by the first call
const CInt PORTAL_TIMEOUT_MS @private = 1000;

<* Connect to the session bus, read the color scheme and listen for changes; stays light without a bus or portal. *>
fn void watch_appearance(Xlib* self) {
	if (catch dbus::load()) return;
	dbus::Error err;
	dbus::error_init(&err);
	dbus::Connection* bus = dbus::bus_get_private(dbus::BUS_SESSION, &err);
	if (!bus) {
		logging::info("no session bus, so the system theme stays light: %s", err.message);
		dbus::error_free(&err);
		return;
	}

	dbus::connection_set_exit_on_disconnect(bus, 0);
	self.bus = bus;
	if (!dbus::connection_get_unix_fd(bus, &self.bus_fd)) self.bus_fd = -1;
	self.prefers_dark = read_dark(bus);
	// without an error to fill, the match is sent without waiting for the bus to confirm it
	dbus::bus_add_match(bus, SCHEME_CHANGES, null);
	dbus::connection_flush(bus);
	logging::info("the system theme is %s", self.prefers_dark ? "dark" : "light");
}

<* Take what arrived on the session bus, and queue APPEARANCE when the color scheme changed between light and dark. *>
fn void read_bus(Xlib* self) {
	if (!self.bus) return;
	if (!dbus::connection_read_write(self.bus, 0)) {
		logging::warn("the session bus closed; the system theme is no longer followed");
		close_bus(self);
		return;
	}
	for (dbus::Message* msg = dbus::connection_pop_message(
		self.bus
	); msg; msg = dbus::connection_pop_message(self.bus)) {
		if (dbus::message_is_signal(msg, PORTAL_SETTINGS, "SettingChanged")) scheme_changed(self, msg);
		dbus::message_unref(msg);
	}
}

<* Close the session bus connection, if there is one. *>
fn void close_bus(Xlib* self) {
	if (!self.bus) return;
	dbus::connection_close(self.bus);
	dbus::connection_unref(self.bus);
	self.bus = null;
	self.bus_fd = -1;
}

// SettingChanged (namespace, key, value); the match rule only lets appearance color-scheme through.
fn void scheme_changed(Xlib* self, dbus::Message* msg) @private {
	dbus::MessageIter args;
	if (!dbus::message_iter_init(msg, &args)) return;
	if (!dbus::message_iter_next(&args) || !dbus::message_iter_next(&args)) return;
	bool dark = scheme_is_dark(&args);
	if (dark == self.prefers_dark) return;
	self.prefers_dark = dark;
	logging::debug("the system theme changed to %s", dark ? "dark" : "light");
	self.push({ .kind = APPEARANCE });
}

// ReadOne gives the value in one variant; Read, all older portals have, in a variant within a variant.
fn bool read_dark(dbus::Connection* bus) @private {
	dbus::Message* reply = read_setting(bus, "ReadOne");
	if (!reply) reply = read_setting(bus, "Read");
	if (!reply) return false;
	defer dbus::message_unref(reply);

	dbus::MessageIter args;
	return dbus::message_iter_init(reply, &args) && scheme_is_dark(&args);
}

fn dbus::Message* read_setting(dbus::Connection* bus, ZString method) @private {
	dbus::Message* call = dbus::message_new_method_call(PORTAL, PORTAL_PATH, PORTAL_SETTINGS, method);
	if (!call) return null;
	defer dbus::message_unref(call);
	dbus::MessageIter args;
	dbus::message_iter_init_append(call, &args);
	ZString name_space = "org.freedesktop.appearance";
	ZString key = "color-scheme";
	dbus::message_iter_append_basic(&args, dbus::TYPE_STRING, &name_space);
	dbus::message_iter_append_basic(&args, dbus::TYPE_STRING, &key);

	dbus::Error err;
	dbus::error_init(&err);
	dbus::Message* reply = dbus::connection_send_with_reply_and_block(bus, call, PORTAL_TIMEOUT_MS, &err);
	if (!reply) {
		logging::debug("the desktop portal did not answer %s: %s", method, err.message);
		dbus::error_free(&err);
	}
	return reply;
}

// Whether the value at `iter`, a uint32 in any number of variants, prefers dark.
fn bool scheme_is_dark(dbus::MessageIter* iter) @private {
	dbus::MessageIter value = *iter;
	while (dbus::message_iter_get_arg_type(&value) == dbus::TYPE_VARIANT) {
		dbus::MessageIter inner;
		dbus::message_iter_recurse(&value, &inner);
		value = inner;
	}
	if (dbus::message_iter_get_arg_type(&value) != dbus::TYPE_UINT32) return false;
	uint scheme;
	dbus::message_iter_get_basic(&value, &scheme);
	return scheme == PREFER_DARK;
}
