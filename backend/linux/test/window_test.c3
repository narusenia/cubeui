module cubeui_linux_test @test @feat(LINUX);
import std::os::env, cubeui, cubeui_linux;

// Needs an X server (a desktop, or Xvfb in CI) and a Vulkan driver; passes without a display.
fn void a_window_opens_draws_and_closes() {
	if (catch env::tget_var("DISPLAY")) return;
	Xlib* platform = cubeui_linux::start(mem)!!;
	defer platform.close();
	Surface window = platform.open_window({ .title = "test", .width = 320, .height = 200 })!!;
	Event e;
	while (platform.next_event(&e, 50)) {
	}
	window.draw({ 30, 60, 90, 255 }, { }, null, null, { });
	window.draw({ 30, 60, 90, 255 }, { }, null, null, { });
	float[<2>] size = window.size();
	assert(size.x == 320 / window.scale() && size.y == 200 / window.scale());
	window.close();
}
