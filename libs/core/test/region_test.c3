module qbui::region_test @test;
import qbui, qbui::entity;

struct Ticker {
	Signal{int} seconds;
	int clicks;
	int label_renders;
}

fn void Ticker.label(&self, Cx* cx) {
	self.label_renders++;
	cx.text(string::tformat("%d", self.seconds.get(cx)), { }, cx.on_click(&Ticker.click));
}

fn void Ticker.click(&self, Cx* cx) => self.clicks++;

fn void Ticker.render(&self, Cx* cx) {
	cx.@div({ .w = 100, .h = 50 }) {
		cx.region(&Ticker.label, { .w = 40, .h = 20 });
	};
}

fn void a_region_renders_alone_when_only_what_it_read_changed() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
	entity::Handle{Ticker} h = entity::create(&app, (Ticker) { .seconds = qbui::signal(&app, 1) });
	app.step(200, 100);
	Ticker* c = h.get(&app)!!;
	uint renders = app.entities.slots[h.index].renders;
	int labels = c.label_renders;
	test::eq(labels, 1);

	c.seconds.set(&app, 2);
	app.step();
	test::eq(c.label_renders, labels + 1);
	test::eq(app.entities.slots[h.index].renders, renders); // the clock itself did not render

	h.notify(&app); // the entity renders: its region with it
	app.step();
	test::eq(c.label_renders, labels + 2);

	// a click in the region reaches the clock
	Element* text = qbui::find_text(app.root_tree(), "2");
	app.click(text.rect.x + 2, text.rect.y + 2);
	test::eq(c.clicks, 1);
}

fn void a_region_made_in_a_slot_freed_below_its_entity_renders_in_the_same_frame() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
	entity::Handle{Ticker} gone = entity::create(&app, (Ticker) { .seconds = qbui::signal(&app, 0) });
	entity::Handle{Ticker} h = entity::create(&app, (Ticker) { .seconds = qbui::signal(&app, 1) });
	gone.release(&app)!!; // its slots are free, below the ticker's
	app.set_root(h);
	app.step(200, 100);
	test::eq(h.get(&app)!!.label_renders, 1);
}
