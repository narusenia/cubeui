module qbui::signal_test @test;
import qbui, qbui::entity;

struct Counter {
	Signal{int} count;
	Signal{String} name;
}

struct Reader {
	entity::Handle{Counter} counter;
	bool peeks;
	int seen;
}

fn void Reader.render(&self, Cx* cx) {
	Counter* c = self.counter.peek(cx)!!;
	self.seen = self.peeks ? c.count.peek(cx) : c.count.get(cx);
	cx.box({ .w = 10, .h = 10 });
}

fn void a_view_renders_again_when_a_signal_it_read_is_set_to_another_value() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Counter} counter = entity::create(
		&app,
		(Counter) { .count = qbui::signal(&app, 1), .name = qbui::signal(&app, "a") }
	);
	entity::Handle{Reader} reader = entity::create(&app, (Reader) { .counter = counter });
	entity::Handle{Reader} peeker = entity::create(&app, (Reader) { .counter = counter, .peeks = true });
	app.frame();
	uint renders = app.entities.slots[reader.index].renders;
	uint peeks = app.entities.slots[peeker.index].renders;

	Counter* c = counter.get(&app)!!;
	c.count.set(&app, 2);
	c.count.set(&app, 3); // twice before a frame: one render
	app.frame();
	test::eq(app.entities.slots[reader.index].renders, renders + 1);
	test::eq(reader.get(&app)!!.seen, 3);
	test::eq(app.entities.slots[peeker.index].renders, peeks); // a peek does not follow it

	c.count.set(&app, 3); // the same value
	app.frame();
	test::eq(app.entities.slots[reader.index].renders, renders + 1);

	String copy = "a".tcopy();
	c.name.set(&app, copy); // the same text in another place
	test::@check(!app.entities.slots[c.name.index].dirty);
}

struct Maker {
	Signal{int} made;
}

fn void Maker.render(&self, Cx* cx) {
	if (!self.made.generation) self.made = qbui::signal(cx, 7);
	cx.box({ .w = 10, .h = 10 });
}

fn void a_signal_made_by_an_entity_goes_with_it() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Maker} maker = entity::create(&app, (Maker) { });
	app.frame();
	Signal{int} made = maker.get(&app)!!.made;
	test::eq(made.get(&app), 7);
	maker.release(&app)!!;
	test::@check(!app.entities.slots[made.index].live);
}
