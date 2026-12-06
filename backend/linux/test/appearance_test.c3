// The fake portal runs in a section without @test, where functions may take parameters.
module cubeui_linux_fake_portal @feat(LINUX);
import std::os::env, std::os::process, cubeui_linux::dbus;

const ZString PATH = "/org/freedesktop/portal/desktop";
const ZString SETTINGS = "org.freedesktop.portal.Settings";

dbus::Connection* bus; // owns the portal's name; set before the thread starts
bool stop; // set by the test once the change arrived

// Answer Read and ReadOne with dark, then announce light every 20 ms until `stop`: the app may add its match rule
// after the first announcement.
fn int serve(void* unused) {
	while (!stop) {
		dbus::connection_read_write(bus, 20);
		for (dbus::Message* msg = dbus::connection_pop_message(bus); msg; msg = dbus::connection_pop_message(bus)) {
			if (dbus::message_is_method_call(msg, SETTINGS, "ReadOne")) answer(msg, 1);
			dbus::message_unref(msg);
		}
		announce(2);
	}
	return 0;
}

fn void answer(dbus::Message* call, uint scheme) {
	dbus::Message* reply = dbus::message_new_method_return(call);
	dbus::MessageIter args;
	dbus::message_iter_init_append(reply, &args);
	append_variant(&args, scheme);
	dbus::connection_send(bus, reply, null);
	dbus::message_unref(reply);
}

fn void announce(uint scheme) {
	dbus::Message* signal = dbus::message_new_signal(PATH, SETTINGS, "SettingChanged");
	dbus::MessageIter args;
	dbus::message_iter_init_append(signal, &args);
	ZString name_space = "org.freedesktop.appearance";
	ZString key = "color-scheme";
	dbus::message_iter_append_basic(&args, dbus::TYPE_STRING, &name_space);
	dbus::message_iter_append_basic(&args, dbus::TYPE_STRING, &key);
	append_variant(&args, scheme);
	dbus::connection_send(bus, signal, null);
	dbus::connection_flush(bus);
	dbus::message_unref(signal);
}

fn void append_variant(dbus::MessageIter* args, uint value) {
	dbus::MessageIter variant;
	dbus::message_iter_open_container(args, dbus::TYPE_VARIANT, "u", &variant);
	dbus::message_iter_append_basic(&variant, dbus::TYPE_UINT32, &value);
	dbus::message_iter_close_container(args, &variant);
}

// A session bus of its own, so a desktop's real portal does not answer; false when there is no dbus-daemon.
fn bool? start_bus(Process* daemon) {
	*daemon = process::spawn({ "dbus-daemon", "--session", "--nofork", "--print-address=1" })!;
	char[512] address;
	sz len;
	while (len == 0 || address[len - 1] != '\n') {
		sz n = daemon.read_stdout(&address[len], address.len - len)!;
		if (n == 0) return false;
		len += n;
	}
	env::set_var("DBUS_SESSION_BUS_ADDRESS", ((String)address[:len]).trim());
	return true;
}

module cubeui_linux_appearance_test @test @feat(LINUX);
import std::os::env, std::os::process, std::thread, cubeui, cubeui_linux, cubeui_linux::dbus, cubeui_linux_fake_portal;

// Needs an X server, libdbus-1 and dbus-daemon; passes without them.
fn void the_portal_color_scheme_sets_dark_and_its_change_comes_as_appearance() {
	if (catch env::tget_var("DISPLAY")) return;
	if (catch dbus::load()) return;
	Process daemon;
	if (!(cubeui_linux_fake_portal::start_bus(&daemon) ?? false)) return;
	defer {
		(void)daemon.terminate();
		daemon.destroy();
		env::clear_var("DBUS_SESSION_BUS_ADDRESS");
	}

	dbus::Connection* bus = dbus::bus_get_private(dbus::BUS_SESSION, null);
	test::@check(bus != null, "cannot connect to the test bus");
	defer {
		dbus::connection_close(bus);
		dbus::connection_unref(bus);
	}
	CInt owner = dbus::bus_request_name(bus, "org.freedesktop.portal.Desktop", dbus::NAME_FLAG_DO_NOT_QUEUE, null);
	test::eq(owner, dbus::REQUEST_NAME_REPLY_PRIMARY_OWNER);
	cubeui_linux_fake_portal::bus = bus;
	cubeui_linux_fake_portal::stop = false;
	Thread portal;
	portal.create(&cubeui_linux_fake_portal::serve, null)!!;

	Xlib* platform = cubeui_linux::start(mem)!!;
	defer platform.close();
	bool dark_at_start = platform.dark();
	Event e;
	for (int i = 0; i < 200; i++) {
		if (platform.next_event(&e, 10) && e.kind == APPEARANCE) break;
	}
	cubeui_linux_fake_portal::stop = true;
	test::eq(portal.join()!!, 0);

	test::@check(dark_at_start, "the portal's dark scheme was not read");
	test::@check(e.kind == APPEARANCE, "no APPEARANCE came");
	test::@check(!platform.dark(), "the change to light was not taken");
}
