module qbui::kit::pan_zoom_test;
import qbui, qbui::entity, qbui::kit::headless;

// A 400 by 300 view of points, which counts the left presses that reach it.
struct Graph {
	entity::Handle{headless::PanZoom} view;
	int presses;
}

fn void Graph.pressed(&self, Cx* cx, PointerEvent event) {
	if (event.button != qbui::LEFT_BUTTON) return cx.propagate();
	self.presses++;
}

fn void Graph.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN, .align = START }) {
		headless::@pan_zoom(cx, self.view, { .w = 400, .h = 300 } ; headless::PanZoom* v) {
			cx.box({ .grow = 1 }, cx.on_pointer_down(&Graph.pressed));
		};
	};
}

module qbui::kit::pan_zoom_test @test;
import qbui, qbui::entity, qbui::kit::headless, std::math;

fn void zooming_keeps_the_point_under_the_pointer_and_stays_within_the_limits() {
	headless::PanZoom v = headless::pan_zoom(2, min_scale: 0.5, max_scale: 8, flip_y: true);
	v.x.offset = 10;
	v.y.offset = 50;
	double x = v.x.to_content(120);
	double y = v.y.to_content(80);
	v.x.zoom_at(120, 1.5);
	v.y.zoom_at(80, 1.5);
	test::eq_approx(v.x.to_content(120), x, delta: 1e-9);
	test::eq_approx(v.y.to_content(80), y, delta: 1e-9);
	test::eq(v.x.scale, 3.0);
	v.x.zoom_at(0, 100);
	test::eq(v.x.scale, 8.0);
	test::@check(v.y.to_content(0) > v.y.to_content(100), "y grows up");
}

fn void panning_and_fitting_give_the_expected_offset_and_scale() {
	headless::PanZoom v = headless::pan_zoom(1, flip_y: true);
	v.size = { .w = 400, .h = 300 };
	v.x.pan(50); // the content moves right: what was at 0 is at 50
	test::eq(v.x.to_view(0), 50.0);
	v.y.pan(30); // down
	test::eq(v.y.to_view(0), 30.0);

	v.fit(0, -1, 100, 1, margin: 20);
	test::eq_approx(v.x.scale, 3.6, delta: 1e-9); // 360 pixels for 100
	test::eq_approx(v.x.to_view(0), 20.0, delta: 1e-9);
	test::eq_approx(v.x.to_view(100), 380.0, delta: 1e-9);
	test::eq_approx(v.y.to_view(1), 20.0, delta: 1e-9); // the top
	test::eq_approx(v.y.to_view(-1), 280.0, delta: 1e-9);
	double[2] seen = v.y.visible(300);
	test::eq_approx(seen[0], -300.0 / 260, delta: 1e-9);
	test::eq_approx(seen[1], 300.0 / 260, delta: 1e-9);
}

fn void conversions_round_trip_and_ticks_keep_a_readable_spacing() {
	headless::PanZoom v = headless::pan_zoom(1, flip_y: true);
	v.x.offset = -3.25;
	v.y.offset = 7;
	foreach (scale : (double[*]) { 0.001, 0.37, 1, 24, 950 }) {
		v.x.scale = v.y.scale = scale;
		test::eq_approx(v.x.to_content(v.x.to_view(12.5)), 12.5, delta: 1e-9);
		test::eq_approx(v.y.to_view(v.y.to_content(99)), 99.0, delta: 1e-6);
		double step = v.x.tick_step(60);
		double pixels = step * scale;
		test::@check(pixels >= 60 - 1e-6 && pixels < 60 * 2.5 + 1e-6, "%f pixels between ticks at %f", pixels, scale);
		double mantissa = step / math::pow(10.0, math::floor(math::log10(step)));
		test::@check(
			math::abs(mantissa - 1) < 1e-6 || math::abs(mantissa - 2) < 1e-6 || math::abs(mantissa - 5) < 1e-6,
			"%f is 1, 2 or 5 times a power of ten",
			step
		);
	}

	v.x.scale = 1; // ceil(-0.5) is -0: the tick at 0 must still be +0, which prints without a minus sign
	v.x.offset = -0.5;
	headless::@ticks(&v.x, 10, 1 ; double value, double at) {
		if (value == 0) test::@check(1 / value > 0, "the tick at 0 is -0");
	};
}

fn void the_wheel_zooms_around_the_pointer_and_a_middle_or_space_drag_pans() {
	App app;
	app.init(mem);
	defer app.free();
	Graph graph = { .view = entity::create(&app, headless::pan_zoom(1, zoom_y: false)) };
	entity::Handle{Graph} h = entity::create(&app, graph);
	app.set_root(h);
	app.step();
	headless::PanZoom* v = graph.view.get(&app)!!;
	test::eq(v.size.w, 400.0f);

	app.scroll({ .kind = SCROLL, .x = 100, .y = 100, .dy = -200 });
	app.step();
	test::@check(v.x.scale > 1 && v.y.scale == 1, "only x zooms");
	test::eq_approx(v.x.to_view(100), 100.0, delta: 1e-9);

	double before = v.x.to_view(0);
	app.pointer({ .kind = POINTER_DOWN, .x = 200, .y = 150, .button = qbui::MIDDLE_BUTTON });
	app.pointer({ .kind = POINTER_MOVE, .x = 230, .y = 140 });
	app.pointer({ .kind = POINTER_UP, .x = 230, .y = 140, .button = qbui::MIDDLE_BUTTON });
	app.step();
	test::eq_approx(v.x.to_view(0), before + 30, delta: 1e-9);
	test::eq_approx(v.y.to_view(0), -10.0, delta: 1e-9);
	test::eq(h.get(&app)!!.presses, 0);
	test::@check(
		app.focused_element(app.root_tree()) != null,
		"the press focused the view's element, so keys reach it"
	);

	app.pointer({ .kind = POINTER_DOWN, .x = 200, .y = 150, .button = qbui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_UP, .x = 200, .y = 150, .button = qbui::LEFT_BUTTON });
	app.step();
	test::eq(h.get(&app)!!.presses, 1); // a left press without Space reaches the content

	app.key({ .kind = KEY_DOWN, .key = Key.SPACE }); // the view has the focus from the press
	app.step(); // the layer over the content comes
	test::@check(v.space, "space held");
	app.pointer({ .kind = POINTER_DOWN, .x = 200, .y = 150, .button = qbui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_MOVE, .x = 190, .y = 150 });
	app.pointer({ .kind = POINTER_UP, .x = 190, .y = 150, .button = qbui::LEFT_BUTTON });
	app.key({ .kind = KEY_UP, .key = Key.SPACE });
	app.step();
	test::eq_approx(v.x.to_view(0), before + 20, delta: 1e-9);
	test::eq(h.get(&app)!!.presses, 1);
}
