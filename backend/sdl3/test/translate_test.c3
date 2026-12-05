module cubeui_sdl3 @test;
import cubeui, cubeui_sdl3::sdl;

fn void union_matches_sdl_size() => test::eq(SdlEvent::size, 128);

fn void mouse_button_fields_land_where_sdl_puts_them() {
	SdlEvent e;
	e.button = { .type = sdl::EVENT_MOUSE_BUTTON_DOWN, .button = 1, .clicks = 2, .x = 12, .y = 34 };

	Event got = translate(&e);

	test::@check(got.kind == POINTER_DOWN);
	test::@check(got.button == 1);
	test::@check(got.clicks == 2);
	test::@check(got.x == 12);
	test::@check(got.y == 34);
	test::eq($reflect(sdl::MouseButtonEvent.x).offset, 28); // offsetof(SDL_MouseButtonEvent, x)
}

fn void close_request_closes_its_window() {
	SdlEvent e = { .window = { .type = sdl::EVENT_WINDOW_CLOSE_REQUESTED, .window_id = 3 } };
	Event got = translate(&e);
	test::@check(got.kind == CLOSE);
	test::eq(got.window, (ulong)3);
}

fn void quit_ends_the_app_and_names_no_window() {
	SdlEvent e = { .type = sdl::EVENT_QUIT };
	Event got = translate(&e);
	test::@check(got.kind == QUIT);
	test::eq(got.window, (ulong)0);
}

fn void frameless_edges_resize() {
	test::@check(edge_area(2, 2, 100, 100) == RESIZE_TOP_LEFT);
	test::@check(edge_area(50, 98, 100, 100) == RESIZE_BOTTOM);
	test::@check(edge_area(99, 50, 100, 100) == RESIZE_RIGHT);
	test::@check(edge_area(50, 50, 100, 100) == NORMAL);
	test::eq(SDL_HIT_TESTS[WindowArea.RESIZE_LEFT.ordinal], 9); // SDL_HITTEST_RESIZE_LEFT
	test::eq(SDL_CURSORS[Cursor.POINTER.ordinal], 11); // SDL_SYSTEM_CURSOR_POINTER
}

fn void wheel_scrolls_at_the_pointer_in_logical_pixels() {
	SdlEvent e;
	e.wheel = { .type = sdl::EVENT_MOUSE_WHEEL, .x = 0.5, .y = 2, .mouse_x = 12, .mouse_y = 34 };

	Event got = translate(&e);

	test::@check(got.kind == SCROLL);
	test::@check(got.x == 12 && got.y == 34);
	// SDL's y grows away from the user, which shows content nearer the start
	test::@check(got.dx == 0.5 * SCROLL_UNIT && got.dy == -2 * SCROLL_UNIT);
	test::eq($reflect(sdl::MouseWheelEvent.mouse_x).offset, 36); // offsetof(SDL_MouseWheelEvent, mouse_x)
}

fn void keys_keep_their_code_and_report_modifiers_and_repeats() {
	SdlEvent e;
	// SDL_SCANCODE_LEFT; SDL_KMOD_LSHIFT | SDL_KMOD_RGUI
	e.key = { .type = sdl::EVENT_KEY_DOWN, .scancode = 80, .mod = 0x0001 | 0x0800, .repeat = true };

	Event got = translate(&e);

	test::@check(got.kind == KEY_DOWN);
	test::@check(got.key == Key.LEFT);
	test::@check(got.mods.shift && got.mods.cmd && !got.mods.ctrl && !got.mods.alt);
	test::@check(got.repeat);
	test::eq($reflect(sdl::KeyboardEvent.scancode).offset, 24); // offsetof(SDL_KeyboardEvent, scancode)
}

fn void letter_keys_are_the_key_without_modifiers() {
	SdlEvent e;
	// SDL_SCANCODE_I with Option and Command: SDL's own keycode would be what Option+I types
	e.key = { .type = sdl::EVENT_KEY_DOWN, .scancode = 12, .key = 0x2c6, .mod = 0x0100 | 0x0400 };

	test::@check(translate(&e).key == 'i');
}
