module qbui_linux_test @test @feat(LINUX);
import std::os::env, qbui, qbui_linux, libc;

// Needs an X server (a desktop, or Xvfb in CI) and a Vulkan driver; passes without a display.
fn void a_window_opens_draws_and_closes() {
	if (catch env::tget_var("DISPLAY")) return;
	Xlib* platform = qbui_linux::start(mem)!!;
	defer platform.close();
	Surface window = platform.open_window({ .title = "test", .width = 320, .height = 200 })!!;
	Event e;
	while (platform.next_event(&e, 50)) {
	}
	window.draw({ 30, 60, 90, 255 }, { }, null, null, { }, { });
	window.draw({ 30, 60, 90, 255 }, { }, null, null, { }, { });
	float[<2>] size = window.size();
	assert(size.x == 320 / window.scale() && size.y == 200 / window.scale());
	window.close();
}

// A signal quits once: a window that guards its closing keeps the app running instead of being asked on every event.
fn void a_signal_sends_quit_once() {
	if (catch env::tget_var("DISPLAY")) return;
	Xlib* platform = qbui_linux::start(mem)!!;
	defer platform.close();
	libc::raise(libc::SIGTERM);
	Event e;
	test::@check(platform.next_event(&e, 0) && e.kind == QUIT);
	while (platform.next_event(&e, 0)) test::@check(e.kind != QUIT);
}
