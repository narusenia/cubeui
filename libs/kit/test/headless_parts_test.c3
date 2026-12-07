module qbui::kit::headless_parts_test;
import qbui, qbui::kit::headless;

// Tabs of the app's own: 40 wide boxes with a 10 px square, the kit's selection and closing.
struct Strip {
	headless::TabItem[3] items;
	usz count;
	sz active;
	Scroll scroll;
	int squares; // drawn by the body in the last render
}

fn void Strip.select(&self, Cx* cx, usz index) => self.active = (sz)index;

fn void Strip.close(&self, Cx* cx, usz index) {
	for (usz i = index; i + 1 < self.count; i++) self.items[i] = self.items[i + 1];
	self.count--;
}

fn void Strip.render(&self, Cx* cx) {
	headless::TabStripLook look = {
		.tabs = { .grow = 1 }, // a scroll region takes no width from its tabs
		.tab = { .w = 40 },
		.shown_tab = { .w = 40 },
		.label = { .grow = 1 },
	};
	self.squares = 0;
	headless::@tab_strip(
		cx,
		self.items[:self.count],
		self.active,
		&self.scroll,
		&Strip.select,
		&Strip.close,
		look ; usz index, bool shown
	) {
		self.squares++;
		cx.box({ .w = 10, .h = 10, .bg = shown ? qbui::rgb(0xff0000) : { } });
	};
}

fn void press(App* app, float x, float y, uint button = qbui::LEFT_BUTTON) {
	app.pointer({ .kind = POINTER_DOWN, .x = x, .y = y, .button = button, .clicks = 1 });
	app.pointer({ .kind = POINTER_UP, .x = x, .y = y, .button = button });
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 300, 100, tmem);
	};
}

module qbui::kit::headless_parts_test @test;
import qbui, qbui::kit::headless, qbui::entity;

fn void a_tab_strip_of_the_apps_own_look_draws_its_tabs_with_a_body_and_keeps_its_behavior() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Strip} h = entity::create(
		&app,
		(Strip) { .items = { { .id = 1 }, { .id = 2 }, { .id = 3 } }, .count = 3 }
	);
	app.set_root(h);
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 300, 100, tmem);
	};
	test::eq(h.get(&app)!!.squares, 3);

	press(&app, 60, 16); // the second tab
	test::eq(h.get(&app)!!.active, 1);
	press(&app, 100, 16, qbui::MIDDLE_BUTTON); // closes the third
	test::eq(h.get(&app)!!.count, (usz)2);
	test::eq(h.get(&app)!!.squares, 2);
}
