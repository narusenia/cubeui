module qbui::kit::knob_test;
import qbui, qbui::entity, qbui::kit;

// A range slider 200 pixels wide over a knob 40 pixels wide.
struct Host {
	entity::Handle{kit::RangeSlider} range;
	entity::Handle{kit::Knob} knob;
	int changes;
}

fn void Host.changed(&self, Cx* cx) => self.changes++;

fn void Host.render(&self, Cx* cx) {
	self.range.on_change(cx, cx.handler(&Host.changed));
	self.knob.on_change(cx, cx.handler(&Host.changed));
	cx.@div({ .flex = COLUMN, .align = START }) {
		cx.view(self.range);
		cx.view(self.knob);
	};
}

// Where the middle of a thumb at `value` is on the range slider, from 0 to 1 over 200 pixels with 16 pixel thumbs.
fn float range_x(float value) => 8 + value * 184;

module qbui::kit::knob_test @test;
import qbui, qbui::entity, qbui::kit, std::math;

fn void the_range_keeps_its_order_and_bounds() {
	kit::RangeSlider s = kit::range_slider(0.9, 0.1, step: 0.05);
	test::eq_approx(s.low, 0.1f, delta: 1e-6);
	test::eq_approx(s.high, 0.9f, delta: 1e-6);
	s.set_low(0.95);
	test::eq_approx(s.low, 0.9f, delta: 1e-6); // not past the high end
	s.set_high(-3);
	test::eq_approx(s.high, 0.9f, delta: 1e-6); // not below the low end
	s.set(-1, 0.42);
	test::eq_approx(s.low, 0f, delta: 1e-6);
	test::eq_approx(s.high, 0.4f, delta: 1e-6); // on a step
}

fn void a_press_takes_the_nearer_thumb_which_the_pointer_and_keys_then_move() {
	App app;
	app.init(mem);
	defer app.free();
	Host host = {
		.range = entity::create(&app, kit::range_slider(0.2, 0.8)),
		.knob = entity::create(&app, kit::knob(0.5)),
	};
	entity::Handle{Host} h = entity::create(&app, host);
	app.set_root(h);
	app.step();
	kit::RangeSlider* s = host.range.get(&app)!!;

	app.pointer({ .kind = POINTER_DOWN, .x = range_x(0.3), .y = 10, .button = qbui::LEFT_BUTTON });
	app.step();
	test::eq_approx(s.low, 0.3f, delta: 1e-4);
	app.pointer({ .kind = POINTER_MOVE, .x = range_x(0.95), .y = 10 });
	app.pointer({ .kind = POINTER_UP, .x = range_x(0.95), .y = 10, .button = qbui::LEFT_BUTTON });
	app.step();
	test::eq_approx(s.low, 0.8f, delta: 1e-4); // stopped at the high thumb
	test::eq_approx(s.high, 0.8f, delta: 1e-4);

	app.click(range_x(0.9), 10); // past both thumbs: the high one
	app.step();
	test::@check(s.high_active, "the high thumb is active");
	test::eq_approx(s.high, 0.9f, delta: 1e-4);
	app.press("right");
	app.step();
	test::eq_approx(s.high, 0.91f, delta: 1e-4);
	app.press("home");
	app.step();
	test::eq_approx(s.high, 0.8f, delta: 1e-4); // as far down as the low end
	test::eq(h.get(&app)!!.changes, 5);
}

fn void a_knob_turns_by_a_drag_and_keys_and_a_double_click_resets_it() {
	App app;
	app.init(mem);
	defer app.free();
	Host host = {
		.range = entity::create(&app, kit::range_slider()),
		.knob = entity::create(&app, kit::knob(0.5)),
	};
	entity::Handle{Host} h = entity::create(&app, host);
	app.set_root(h);
	app.step();
	kit::Knob* k = host.knob.get(&app)!!;
	float top = 20; // below the range slider, 16 + 4 high

	// 20 pixels up of the 200 for the whole range, then 20 more with Shift, ten times finer
	app.pointer({ .kind = POINTER_DOWN, .x = 20, .y = top + 20, .button = qbui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_MOVE, .x = 20, .y = top });
	app.step();
	test::eq_approx(k.value, 0.6f, delta: 1e-4);
	app.pointer({ .kind = POINTER_MOVE, .x = 20, .y = top - 20, .mods = { .shift = true } });
	app.pointer({ .kind = POINTER_UP, .x = 20, .y = top - 20, .button = qbui::LEFT_BUTTON });
	app.step();
	test::eq_approx(k.value, 0.61f, delta: 1e-4);

	app.press("right");
	app.step();
	test::eq_approx(k.value, 0.62f, delta: 1e-4);
	app.press("end");
	app.step();
	test::eq_approx(k.value, 1f, delta: 1e-4);

	app.pointer({ .kind = POINTER_DOWN, .x = 20, .y = top + 20, .button = qbui::LEFT_BUTTON, .clicks = 2 });
	app.pointer({ .kind = POINTER_UP, .x = 20, .y = top + 20, .button = qbui::LEFT_BUTTON });
	app.step();
	test::eq_approx(k.value, 0.5f, delta: 1e-4);

	// a knob turned around points at the pointer: a quarter turn right of up is 2/3 of the way from the middle to max
	k.around = true;
	app.pointer({ .kind = POINTER_DOWN, .x = 39, .y = top + 20, .button = qbui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_UP, .x = 39, .y = top + 20, .button = qbui::LEFT_BUTTON });
	app.step();
	test::eq_approx(k.value, 0.5f + 0.5f * 2 / 3, delta: 1e-3);
}
