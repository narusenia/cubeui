module cubeui_windows_test @test @feat(WIN32);
import cubeui, cubeui_windows;

// Needs a desktop session and a Vulkan driver (lavapipe in CI).
fn void a_window_opens_draws_and_closes() {
	Win32* platform = cubeui_windows::start(mem)!!;
	defer platform.close();
	Surface window = platform.open_window({ .title = "test", .width = 320, .height = 200 })!!;
	Event e;
	while (platform.next_event(&e, 50)) {
	}
	window.draw({ 30, 60, 90, 255 }, { }, null, null, { });
	window.draw({ 30, 60, 90, 255 }, { }, null, null, { });
	float[<2>] size = window.size();
	assert(size.x == 320 && size.y == 200, "%s", size);
	window.close();
}

fn void text_put_on_the_clipboard_comes_back() {
	Win32* platform = cubeui_windows::start(mem)!!;
	defer platform.close();
	platform.set_clipboard("cubeui クリップボード 🎉");
	@pool() {
		test::eq(platform.clipboard(tmem), "cubeui クリップボード 🎉");
	};
}

fn void a_wake_ends_a_wait_with_an_empty_event() {
	Win32* platform = cubeui_windows::start(mem)!!;
	defer platform.close();
	platform.wake();
	Event e;
	assert(platform.next_event(&e, 5000));
	test::eq(e.kind, EventKind.NONE);
}

fn void virtual_keys_map_to_cubeui_keys() {
	test::eq(cubeui_windows::key_of('A'), (Key)'a');
	test::eq(cubeui_windows::key_of('7'), (Key)'7');
	test::eq(cubeui_windows::key_of(0x0D), Key.ENTER);
	test::eq(cubeui_windows::key_of(0x71), Key.F2);
	test::eq(cubeui_windows::key_of(0x25), Key.LEFT);
}
