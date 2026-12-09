module qbui::memo_test @test;
import qbui, qbui::entity;

struct Cart {
	Signal{int} price;
	Signal{int} count;
	Signal{bool} use_count;
	int computes;
	int total_seen;
	int saves;
	int saved;
}

fn int Cart.total(&self, Cx* cx) {
	self.computes++;
	return self.use_count.get(cx) ? self.price.get(cx) * self.count.get(cx) : self.price.get(cx);
}

fn void Cart.save(&self, Cx* cx) {
	self.saves++;
	self.saved = cx.memo(&Cart.total);
}

fn void Cart.render(&self, Cx* cx) {
	self.total_seen = cx.memo(&Cart.total);
	self.total_seen += cx.memo(&Cart.total) * 0; // read twice: computed once
	cx.effect(&Cart.save);
	cx.box({ .w = 10, .h = 10 });
}

fn void a_memo_computes_once_and_again_only_after_what_it_read_changed() {
	App app;
	app.init(mem);
	defer app.free();
	Cart cart = {
		.price = qbui::signal(&app, 3),
		.count = qbui::signal(&app, 2),
		.use_count = qbui::signal(&app, true)
	};
	entity::Handle{Cart} h = entity::create(&app, cart);
	app.frame();
	Cart* c = h.get(&app)!!;
	test::eq(c.total_seen, 6);
	test::eq(c.computes, 1);

	c.count.set(&app, 4);
	app.frame();
	test::eq(c.total_seen, 12);
	test::eq(c.computes, 2);

	c.use_count.set(&app, false);
	app.frame();
	test::eq(c.total_seen, 3);
	test::eq(c.computes, 3);
	c.count.set(&app, 9); // no longer read
	app.frame();
	test::eq(c.computes, 3);

	uint renders = app.entities.slots[h.index].renders;
	c.use_count.set(&app, true);
	c.count.set(&app, 1); // 3 * 1: the same total as before
	app.frame();
	test::eq(c.computes, 4);
	test::eq(app.entities.slots[h.index].renders, renders); // the view does not render for an equal value
}

fn void an_effect_runs_after_the_first_render_and_after_each_change_it_read() {
	App app;
	app.init(mem);
	defer app.free();
	Cart cart = {
		.price = qbui::signal(&app, 3),
		.count = qbui::signal(&app, 2),
		.use_count = qbui::signal(&app, true)
	};
	entity::Handle{Cart} h = entity::create(&app, cart);
	app.frame();
	Cart* c = h.get(&app)!!;
	test::eq(c.saves, 0); // registered in the render; it runs in the next frame
	test::@check(app.needs_frame());
	app.frame();
	test::eq(c.saves, 1);
	test::eq(c.saved, 6);

	app.frame();
	test::eq(c.saves, 1); // nothing it read changed
	c.count.set(&app, 5);
	app.frame();
	test::eq(c.saves, 2);
	test::eq(c.saved, 15);
	test::@check(!app.needs_frame());
}

struct Loop {
	Signal{int} seed;
}

fn int Loop.a(&self, Cx* cx) => cx.memo(&Loop.b) + self.seed.get(cx);
fn int Loop.b(&self, Cx* cx) => cx.memo(&Loop.a) + 1;

fn void Loop.render(&self, Cx* cx) {
	cx.textf("%d", cx.memo(&Loop.a));
}

fn void memos_that_read_each_other_stop_instead_of_looping() {
	App app;
	app.init(mem);
	defer app.free();
	entity::create{Loop}(&app, { .seed = qbui::signal(&app, 1) });
	app.frame();
	app.frame(); // returns: the cycle is cut
}

struct Diamond {
	Signal{int} s;
	int shown;
}

fn int Diamond.a(&self, Cx* cx) => self.s.get(cx) * 2;

// reads `a`, made after it in the slots, so it computes before `a` in a spread
fn int Diamond.b(&self, Cx* cx) => self.s.get(cx) + cx.memo(&Diamond.a);

fn void Diamond.render(&self, Cx* cx) {
	self.shown = cx.memo(&Diamond.b);
	cx.box({ .w = 10, .h = 10 });
}

fn void a_memo_reading_another_follows_it_in_a_handler_and_while_the_theme_changes() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Diamond} h = entity::create(&app, (Diamond) { .s = qbui::signal(&app, 1) });
	app.frame();
	Diamond* d = h.get(&app)!!;
	test::eq(d.shown, 3);

	d.s.set(&app, 2);
	app.frame();
	test::eq(d.shown, 6);

	d.s.set(&app, 3); // read in a handler before the frame
	Cx cx = { .app = &app, .entity = h.index };
	test::eq(cx.memo(&Diamond.b), 9);
	app.frame();
	test::eq(d.shown, 9);

	app.set_theme(qbui::DARK); // every view renders during the change
	d.s.set(&app, 4);
	app.frame();
	test::eq(d.shown, 12);
}
