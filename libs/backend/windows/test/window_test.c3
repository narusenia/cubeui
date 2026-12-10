module qbui_windows_test @test @feat(WIN32);
import qbui, qbui_windows, std::os::win32;

// Needs a desktop session and a Vulkan driver (lavapipe in CI).
fn void a_window_opens_draws_and_closes() {
	Win32* platform = qbui_windows::start(mem)!!;
	defer platform.close();
	Surface window = platform.open_window({ .title = "test", .width = 320, .height = 200 })!!;
	Event e;
	while (platform.next_event(&e, 50)) {
	}
	window.draw({ 30, 60, 90, 255 }, { }, null, null, { }, { });
	window.draw({ 30, 60, 90, 255 }, { }, null, null, { }, { });
	float[<2>] size = window.size();
	assert(size.x == 320 && size.y == 200, "%s", size);
	window.close();
}

fn void text_put_on_the_clipboard_comes_back() {
	Win32* platform = qbui_windows::start(mem)!!;
	defer platform.close();
	platform.set_clipboard("qbui クリップボード 🎉");
	@pool() {
		test::eq(platform.clipboard(tmem), "qbui クリップボード 🎉");
	};
}

fn void a_wake_ends_a_wait_with_an_empty_event() {
	Win32* platform = qbui_windows::start(mem)!!;
	defer platform.close();
	platform.wake();
	Event e;
	assert(platform.next_event(&e, 5000));
	test::eq(e.kind, EventKind.NONE);
}

fn void virtual_keys_map_to_qbui_keys() {
	test::eq(qbui_windows::key_of('A'), (Key)'a');
	test::eq(qbui_windows::key_of('7'), (Key)'7');
	test::eq(qbui_windows::key_of(0x0D), Key.ENTER);
	test::eq(qbui_windows::key_of(0x71), Key.F2);
	test::eq(qbui_windows::key_of(0x25), Key.LEFT);
}

fn void the_converted_part_of_a_composition_is_its_selection_in_utf8_bytes() {
	Char16[] text = { 0x304D, 0x3087, 0x3046, 0x306F }; // きょうは
	test::eq(qbui_windows::selection_of(text, { 1, 1, 1, 0 }), (int[2]) { 0, 9 });
	test::eq(qbui_windows::selection_of(text, { 2, 3, 3, 2 }), (int[2]) { 3, 6 });
	test::eq(qbui_windows::selection_of(text, { 0, 0, 0, 0 }), (int[2]) { -1, 0 });
	Char16[] emoji = { 'a', 0xD83C, 0xDF89 }; // a🎉
	test::eq(qbui_windows::selection_of(emoji, { 0, 1, 1 }), (int[2]) { 1, 4 });
}

fn void dropped_files_come_as_file_drops_then_an_end() {
	Win32* platform = qbui_windows::start(mem)!!;
	defer platform.close();
	Surface window = platform.open_window({ .title = "test", .width = 320, .height = 200 })!!;
	defer window.close();
	Win32Window* w = (Win32Window*)window.ptr;
	Event e;
	while (platform.next_event(&e, 50)) {
	}

	// what Explorer hands over: a DROPFILES header, then the paths in UTF-16, each ending in 0, and a final 0
	Char16[] names = { 'C', ':', '\\', 'a', 0, 'C', ':', '\\', 0x3042, 0, 0 };
	uint header = 20;
	Win32_HGLOBAL drop = win32::globalAlloc(0x0042, (Win32_SIZE_T)(header + names.len * Char16::size));
	char* data = win32::globalLock(drop);
	*(uint*)data = header; // where the paths start
	*(int*)(data + 4) = 10; // the drop point in client pixels
	*(int*)(data + 8) = 20;
	*(int*)(data + 16) = 1; // the paths are UTF-16
	mem::copy(data + header, names.ptr, names.len * Char16::size);
	win32::globalUnlock(drop);
	qbui_windows::take_drop(w, (Win32_HANDLE)drop);

	assert(platform.next_event(&e, 0));
	test::eq(e.kind, EventKind.FILE_DROP);
	test::eq(e.text, "C:\\a");
	test::eq(e.x, 10 / w.pixel_scale);
	test::eq(e.y, 20 / w.pixel_scale);
	assert(platform.next_event(&e, 0));
	test::eq(e.text, "C:\\あ");
	assert(platform.next_event(&e, 0));
	test::eq(e.kind, EventKind.FILE_DROP_END);
}

fn void the_paths_of_a_dialog_are_one_path_or_a_folder_and_names() {
	Char16[] one = { 'C', ':', '\\', 'a', 0, 0 };
	String[] paths = qbui_windows::paths_of(one, tmem);
	test::eq(paths.len, 1);
	test::eq(paths[0], "C:\\a");
	Char16[] several = { 'C', ':', '\\', 'd', 0, 'x', 0, 0x3042, 0, 0 };
	paths = qbui_windows::paths_of(several, tmem);
	test::eq(paths.len, 2);
	test::eq(paths[0], "C:\\d\\x");
	test::eq(paths[1], "C:\\d\\あ");
	test::eq(qbui_windows::paths_of((Char16[]) { 0, 0 }, tmem).len, 0);
	Char16[] rooted = { 'C', ':', '\\', 0, 'x', 0, 0 };
	test::eq(qbui_windows::paths_of(rooted, tmem)[0], "C:\\x");
	Char16[] saved = { 'C', ':', '\\', 'a', 0, 'x', 't', 0, 0 }; // what is left of a longer name
	paths = qbui_windows::paths_of(saved, tmem, multiple: false);
	test::@check(paths.len == 1 && paths[0] == "C:\\a");
}

fn void menu_chords_and_labels_show_as_windows_writes_them() {
	@pool() {
		test::eq(qbui_windows::chord_label("Primary+Shift+Z"), "Ctrl+Shift+Z");
		test::eq(qbui_windows::chord_label("+"), "+");
		test::eq(qbui_windows::chord_label("primary++"), "Ctrl++");
		test::eq(qbui_windows::label_of("Save & Close"), "Save && Close");
	};
}
