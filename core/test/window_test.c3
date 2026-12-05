module cubeui::window_test @test;
import cubeui, cubeui::entity, cubeui::stub;

struct Pane {
	int clicks;
}

fn void Pane.click(&self, Cx* cx) => self.clicks++;

fn void Pane.render(&self, Cx* cx) {
	cx.@div({ }) {
		cx.box({ .w = 50, .h = 50 }, cx.on_click(&Pane.click));
	};
}

fn void events_reach_the_window_they_name_and_run_ends_with_the_last_window() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Pane} first = entity::create(&app, (Pane) { });
	entity::Handle{Pane} second = entity::create(&app, (Pane) { });

	Stub one = {
		.number = 1,
		.events = {
			{ .kind = POINTER_MOVE, .window = 2, .x = 10, .y = 10 },
			{ .kind = POINTER_DOWN, .window = 2, .x = 10, .y = 10, .button = 1 },
			{ .kind = POINTER_UP, .window = 2, .x = 10, .y = 10, .button = 1 },
			{ .kind = POINTER_MOVE, .window = 9, .x = 10, .y = 10 }, // a window that is gone
			{ .kind = CLOSE, .window = 2 },
			{ .kind = CLOSE, .window = 1 },
		},
	};
	Stub two = { .number = 2 };
	app.set_platform(&one);
	app.add_window(&one, first.index, first.generation);
	app.add_window(&two, second.index, second.generation);
	app.run();

	test::eq(second.get(&app)!!.clicks, 1);
	test::eq(first.get(&app)!!.clicks, 0);
	test::@check(!app.has_windows());
	test::eq(app.windows.len(), 1); // the first window stays, without a surface
}
