module cubeui_sdl3 @test;
import cubeui, cubeui_sdl3::sdl;

fn void union_matches_sdl_size() => test::eq(SdlEvent::size, 128);

fn void mouse_button_fields_land_where_sdl_puts_them() {
	SdlEvent e;
	e.button = { .type = sdl::EVENT_MOUSE_BUTTON_DOWN, .button = 1, .x = 12, .y = 34 };

	Event got = translate(&e);

	test::@check(got.kind == POINTER_DOWN);
	test::@check(got.button == 1);
	test::@check(got.x == 12);
	test::@check(got.y == 34);
	test::eq($reflect(sdl::MouseButtonEvent.x).offset, 28); // offsetof(SDL_MouseButtonEvent, x)
}

fn void close_request_quits() {
	SdlEvent e = { .type = sdl::EVENT_WINDOW_CLOSE_REQUESTED };
	test::@check(translate(&e).kind == QUIT);
}

fn void frameless_edges_resize() {
	test::@check(edge_area(2, 2, 100, 100) == RESIZE_TOP_LEFT);
	test::@check(edge_area(50, 98, 100, 100) == RESIZE_BOTTOM);
	test::@check(edge_area(99, 50, 100, 100) == RESIZE_RIGHT);
	test::@check(edge_area(50, 50, 100, 100) == NORMAL);
	test::eq(WindowArea.RESIZE_LEFT.ordinal, 9); // SDL_HITTEST_RESIZE_LEFT
}
