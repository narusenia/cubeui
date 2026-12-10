module qbui::entity_test @test;
import qbui;

struct Counter {
	int count;
}
alias CounterHandle = Handle{Counter};

fn void create_get_and_update() {
	App app;
	app.init(mem);
	defer app.free();

	CounterHandle h = qbui::create(&app, { 3 });
	h.get(&app).count++;

	test::eq(h.get(&app).count, 4);
}

fn void released_handle_is_stale() {
	App app;
	app.init(mem);
	defer app.free();

	CounterHandle h = qbui::create(&app, { 1 });
	h.release(&app)!!;

	test::eq(@catch(h.try_get(&app)), qbui::STALE_HANDLE);
	test::eq(@catch(h.release(&app)), qbui::STALE_HANDLE);
}

fn void reused_slot_keeps_old_handle_stale() {
	App app;
	app.init(mem);
	defer app.free();

	CounterHandle old = qbui::create(&app, { 1 });
	old.release(&app)!!;
	CounterHandle fresh = qbui::create(&app, { 2 });

	test::eq(fresh.index, old.index);
	test::eq(@catch(old.try_get(&app)), qbui::STALE_HANDLE);
	test::eq(fresh.get(&app).count, 2);
}

fn void zero_handle_is_stale() {
	App app;
	app.init(mem);
	defer app.free();

	qbui::create{Counter}(&app, { 1 });
	CounterHandle zero;

	test::eq(@catch(zero.try_get(&app)), qbui::STALE_HANDLE);
}

fn void owned_entity_goes_with_its_owner() {
	App app;
	app.init(mem);
	defer app.free();

	CounterHandle parent = qbui::create(&app, { 1 });
	Cx cx = { .app = &app, .entity = parent.index, .elements = &app.message_arena };
	CounterHandle child = cx.own((Counter) { 2 });
	test::eq(child.get(&app).count, 2);

	parent.release(&app)!!;
	test::eq(@catch(child.try_get(&app)), qbui::STALE_HANDLE);
}

fn void adopted_entity_goes_with_its_owner() {
	App app;
	app.init(mem);
	defer app.free();

	CounterHandle parent = qbui::create(&app, { 1 });
	CounterHandle child = qbui::create(&app, { 2 });
	Cx cx = { .app = &app, .entity = parent.index, .elements = &app.message_arena };
	cx.adopt(child);

	parent.release(&app)!!;
	test::eq(@catch(child.try_get(&app)), qbui::STALE_HANDLE);
}

fn void pointer_survives_later_creates() {
	App app;
	app.init(mem);
	defer app.free();

	CounterHandle h = qbui::create(&app, { 7 });
	Counter* p = h.get(&app);
	for (int i = 0; i < 100; i++) qbui::create{Counter}(&app, { i });

	test::eq(p.count, 7);
	test::eq((sz)p, (sz)h.get(&app));
}

struct Echo {
	int received;
}

fn void Echo.update(&self, Cx* cx, int msg) {
	self.received++;
	qbui::current{Echo}(cx).send(cx, msg); // answers every message with another, forever
}

fn void a_message_loop_stops_at_the_frame_limit() {
	App app;
	app.init(mem);
	defer app.free();

	Handle{Echo} h = qbui::create(&app, { });
	h.send(&app, 1);
	app.frame();

	test::eq(h.get(&app).received, (int)qbui::MAX_MESSAGES_PER_FRAME);
	test::@check(!app.messages.len()); // the rest were dropped, so the next frame is not busy
	test::@check(app.warned_message_loop);
}

fn void a_change_through_a_handle_renders_the_entity_again() {
	App app;
	app.init(mem);
	defer app.free();
	Handle{Tally2} h = qbui::create(&app, (Tally2) { });
	app.frame();
	Tally2* t = h.edit(&app);
	t.total = 3;
	test::@check(app.entities.slots[h.index].dirty, "notified");
	test::eq(h.get(&app).total, 3);
}

struct Tally2 {
	int total;
}

fn void Tally2.render(&self, Cx* cx) => cx.box({ .w = 1, .h = 1 });
