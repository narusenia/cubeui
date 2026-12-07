module qbui_macos @test;
import qbui, libc;

// A signal quits once: a window that guards its closing keeps the app running instead of being asked on every event.
fn void a_signal_sends_quit_once() {
	Mac* platform = start(mem)!!;
	defer platform.close();
	libc::raise(libc::SIGTERM);
	Event e;
	test::@check(platform.next_event(&e, 0) && e.kind == QUIT);
	while (platform.next_event(&e, 0)) test::@check(e.kind != QUIT);
}
