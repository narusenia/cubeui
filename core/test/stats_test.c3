module cubeui::stats_test @test;
import cubeui, cubeui::entity, cubeui::stub;

// A 100 px wide box on the left that changes color under the pointer.
struct Page {
	int unused;
}

fn void Page.render(&self, Cx* cx) {
	cx.@div({ }) {
		cx.@div({ .w = 100, .bg = cubeui::rgb(0x336699), .hover = { .bg = cubeui::rgb(0x6699cc) } }) {
		};
	};
}

macro Stats run(Event[] events) {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Page} page = entity::create{Page}(&app, { });

	Stub stub = { .events = events };
	app.set_platform(&stub);
	app.add_window(&stub, page.index, page.generation);
	app.run();
	return app.stats;
}

fn void nothing_is_drawn_again_while_nothing_changes() {
	Stats stats = run(
		{
			{ .kind = POINTER_MOVE, .x = 150, .y = 10 },
			{ .kind = POINTER_MOVE, .x = 160, .y = 20 },
			{ .kind = KEY_DOWN, .key = (Key)'a' }, // Page has no key method
			{ .kind = SCROLL, .x = 150, .y = 10, .dy = 10 }, // and no scroll region
		}
	);

	test::eq(stats.frames, (ulong)1);
	test::eq(stats.renders, (ulong)1);
	test::eq(stats.quads, 1);
}

fn void hovering_another_element_draws_a_frame_without_rendering() {
	Stats stats = run(
		{
			{ .kind = POINTER_MOVE, .x = 150, .y = 10 }, // before the first frame: nothing is hovered yet
			{ .kind = POINTER_MOVE, .x = 50, .y = 10 },
		}
	);

	test::eq(stats.frames, (ulong)2);
	test::eq(stats.renders, (ulong)1);
}

fn void the_overlay_key_draws_a_frame() {
	Stats stats = run(
		{
			{ .kind = KEY_DOWN, .key = (Key)'i', .mods = { .cmd = true, .alt = true } },
			{ .kind = KEY_DOWN, .key = (Key)'i', .mods = { .cmd = true, .alt = true } },
		}
	);

	test::eq(stats.frames, (ulong)2); // the first key is handled before the first frame
	test::eq(stats.renders, (ulong)1);
}
