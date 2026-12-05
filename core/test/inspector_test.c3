module cubeui::inspector_test @test;
import cubeui, cubeui::entity;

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
		cubeui::layout(app.root_tree(), 100, 100, tmem);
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

	for (int i = 0; i < cubeui::MESSAGE_LOG_SIZE + 1; i++) h.send(&app, i == 0 ? Tick.TWICE : Tick.ONCE);
	app.frame();

	test::eq(app.logged_count(), cubeui::MESSAGE_LOG_SIZE);
	test::eq(app.logged(cubeui::MESSAGE_LOG_SIZE - 1).value, "ONCE"); // TWICE was the oldest
}

fn void picking_notes_the_element_and_its_ancestors_instead_of_clicking() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Clicker} h = entity::create(&app, (Clicker) { });
	app.start_picking();

	click_at(&app, 5);
	app.frame();

	test::eq(h.get(&app)!!.clicks, 0);
	test::@check(!app.picking);
	@pool() {
		String[] lines = app.picked.str_view().tsplit("\n");
		test::@check(lines[0].starts_with("div 0,0 10x10 w=10 h=10  @"));
		test::@check(lines[0].ends_with("inspector_test.c3:49"));
		test::@check(lines[1].starts_with("div 0,0 100x100"));
	};

	click_at(&app, 5); // picked once: the next press clicks
	app.frame();
	test::eq(h.get(&app)!!.clicks, 1);
}
