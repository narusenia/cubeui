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
