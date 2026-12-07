module qbui::inspector_test @test;
import qbui, qbui::entity, qbui::stub, std::collections::list;

struct Spot {
	float x, y;
}

struct Tracker {
	String name;
	int count;
	Spot at; // a struct field: its fields one level down
	entity::Handle{Tracker} next; // a handle shows the slot
}

fn void an_entity_tells_its_type_and_fields() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Tracker} first = entity::create(&app, (Tracker) { .name = "first" });
	entity::create{Tracker}(&app, { .name = "second", .count = 3, .at = { 1, 2 }, .next = first });

	entity::Slot* slot = &app.entities.slots[1];
	test::eq(slot.name, "Tracker");
	@pool() {
		DString out;
		out.tinit();
		slot.describe(&out, slot.value.ptr);
		test::eq(out.str_view(), "name = second\ncount = 3\nat.x = 1.000000\nat.y = 2.000000\nnext = #0\n");
	};
}

enum Tick {
	ONCE,
	TWICE,
}

struct Clicker {
	int clicks;
}

fn void Clicker.update(&self, Cx* cx, Tick tick) => self.clicks += tick == TWICE ? 2 : 1;

fn void Clicker.click(&self, Cx* cx) => self.clicks++;

fn void Clicker.add(&self, Cx* cx, int n) => self.clicks += n;

fn void Clicker.render(&self, Cx* cx) {
	cx.@div({ .align = START }) {
		cx.box({ .w = 10, .h = 10 }, cx.on_click(&Clicker.click));
		cx.box({ .w = 10, .h = 10 }, cx.on_click(&Clicker.add, 5));
	};
}

macro void click_at(App* app, float x) {
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 100, 100, tmem);
	};
	app.pointer({ .kind = POINTER_DOWN, .x = x, .y = 5, .button = 1 });
	app.pointer({ .kind = POINTER_UP, .x = x, .y = 5, .button = 1 });
}

fn void the_log_keeps_delivered_messages_and_handlers_newest_first() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Clicker} h = entity::create(&app, (Clicker) { });
	app.log_messages(true);

	h.send(&app, Tick.TWICE);
	click_at(&app, 5);
	click_at(&app, 15);
	app.frame();

	test::eq(app.logged_count(), 3);
	test::eq(app.logged(0).label, "&Clicker.add");
	test::eq(app.logged(0).value, "5");
	test::eq(app.logged(1).label, "&Clicker.click");
	test::eq(app.logged(1).value, "");
	test::eq(app.logged(2).type, "Clicker");
	test::eq(app.logged(2).label, "Tick");
	test::eq(app.logged(2).value, "TWICE");
}

fn void the_log_drops_the_oldest_beyond_its_size() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Clicker} h = entity::create(&app, (Clicker) { });
	app.log_messages(true);

	for (int i = 0; i < qbui::MESSAGE_LOG_SIZE + 1; i++) h.send(&app, i == 0 ? Tick.TWICE : Tick.ONCE);
	app.frame();

	test::eq(app.logged_count(), qbui::MESSAGE_LOG_SIZE);
	test::eq(app.logged(qbui::MESSAGE_LOG_SIZE - 1).value, "ONCE"); // TWICE was the oldest
}

fn void picking_notes_the_element_instead_of_clicking() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Clicker} h = entity::create(&app, (Clicker) { });
	app.start_picking();

	click_at(&app, 5);
	app.frame();

	test::eq(h.get(&app)!!.clicks, 0);
	test::@check(!app.picking);
	Element* button = app.root_tree().first_child;
	test::eq(app.picked, button.key());
	test::eq(button.line, 49);

	click_at(&app, 5); // picked once: the next press clicks
	app.frame();
	test::eq(h.get(&app)!!.clicks, 1);
}

fn void picking_outlines_the_element_under_the_pointer() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Clicker} h = entity::create(&app, (Clicker) { });
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 100, 100, tmem);
	};
	app.pointer({ .kind = POINTER_MOVE, .x = 5, .y = 5 });

	@pool() {
		List{Quad} quads;
		quads.tinit();
		app.draw_pick(app.window, &quads);
		test::eq(quads.len(), 0); // not picking
		app.start_picking();
		app.draw_pick(app.window, &quads);
		test::eq(quads.len(), 1);
		test::@check(quads[0].bounds == (float[4]) { 0, 0, 10, 10 });
	};
}

fn void the_inspector_opens_in_a_window_of_its_own_and_lists_the_entities() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Clicker} h = entity::create(&app, (Clicker) { });
	Stub two = { .number = 2 };
	Stub one = { .number = 1, .opens = &two };
	app.set_platform(&one);
	app.add_window(&one, h.index, h.generation);

	test::@check(app.inspector_key({ .kind = KEY_DOWN, .key = qbui::INSPECTOR_KEY, .mods = qbui::OVERLAY_MODS }));
	test::eq(app.windows.len(), 2);
	test::@check(app.logging);
	app.frame();
	entity::Slot* inspector = &app.entities.slots[app.inspector_index];
	@pool() {
		test::@check(qbui::dump(inspector.tree, tmem).contains("\"Clicker\""));
	};

	h.send(&app, Tick.ONCE);
	app.frame(); // the clicker renders, so the inspector renders again on the next frame
	test::@check(inspector.dirty);

	app.toggle_inspector();
	test::eq(app.windows.len(), 1);
	test::@check(!app.logging);
	test::@check(!inspector.live);
}

fn void closing_the_last_other_window_closes_the_inspector() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Clicker} h = entity::create(&app, (Clicker) { });
	Stub two = { .number = 2 };
	Stub one = { .number = 1, .opens = &two };
	app.set_platform(&one);
	app.add_window(&one, h.index, h.generation);
	app.toggle_inspector();

	app.close_window(app.windows[0]);
	test::@check(!app.has_windows());
	test::eq(app.inspector_generation, (uint)0);
}

fn void the_style_shown_for_an_element_lists_only_fields_that_differ_from_the_defaults() {
	Scroll scroll;
	Style s = {
		.flex = COLUMN,
		.p = 16,
		.bg = qbui::rgb(0x1a1a1a),
		.hover = { .bg = qbui::rgb(0x2a2a2a) },
		.nowrap = true,
		.scroll = &scroll
	};
	@pool() {
		DString out;
		out.tinit();
		qbui::describe_style(&out, &s);
		test::eq(
			out.str_view(),
			"flex = COLUMN\np = 16\nbg = #1a1a1aff\nhover.bg = #2a2a2aff\nnowrap = true\nscroll = set\n"
		);
		out.clear();
		qbui::describe_style(&out, &&(Style) { });
		test::eq(out.str_view(), "");
	};
}
