module qbui::entity_test @test;
import qbui, qbui::entity;

struct Counter {
	int count;
}
alias CounterHandle = entity::Handle{Counter};

fn void create_get_and_update() {
	App app;
	app.init(mem);
	defer app.free();

	CounterHandle h = entity::create(&app, { 3 });
	h.get(&app)!!.count++;

	test::eq(h.get(&app)!!.count, 4);
}

fn void released_handle_is_stale() {
	App app;
	app.init(mem);
	defer app.free();

	CounterHandle h = entity::create(&app, { 1 });
	h.release(&app)!!;

	test::eq(@catch(h.get(&app)), entity::STALE_HANDLE);
	test::eq(@catch(h.release(&app)), entity::STALE_HANDLE);
}

fn void reused_slot_keeps_old_handle_stale() {
	App app;
	app.init(mem);
	defer app.free();

	CounterHandle old = entity::create(&app, { 1 });
	old.release(&app)!!;
	CounterHandle fresh = entity::create(&app, { 2 });

	test::eq(fresh.index, old.index);
	test::eq(@catch(old.get(&app)), entity::STALE_HANDLE);
	test::eq(fresh.get(&app)!!.count, 2);
}

fn void zero_handle_is_stale() {
	App app;
	app.init(mem);
	defer app.free();

	entity::create{Counter}(&app, { 1 });
	CounterHandle zero;

	test::eq(@catch(zero.get(&app)), entity::STALE_HANDLE);
}

fn void pointer_survives_later_creates() {
	App app;
	app.init(mem);
	defer app.free();

	CounterHandle h = entity::create(&app, { 7 });
	Counter* p = h.get(&app)!!;
	for (int i = 0; i < 100; i++) entity::create{Counter}(&app, { i });

	test::eq(p.count, 7);
	test::eq((sz)p, (sz)h.get(&app)!!);
}

struct Echo {
	int received;
}

fn void Echo.update(&self, Cx* cx, int msg) {
	self.received++;
	entity::current{Echo}(cx).send(cx, msg); // answers every message with another, forever
}

fn void a_message_loop_stops_at_the_frame_limit() {
	App app;
	app.init(mem);
	defer app.free();

	entity::Handle{Echo} h = entity::create(&app, { });
	h.send(&app, 1);
	app.frame();

	test::eq(h.get(&app)!!.received, (int)qbui::MAX_MESSAGES_PER_FRAME);
	test::@check(!app.messages.len()); // the rest were dropped, so the next frame is not busy
	test::@check(app.warned_message_loop);
}

fn void a_change_through_a_handle_renders_the_entity_again() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Tally2} h = entity::create(&app, (Tally2) { });
	app.frame();
	h.@change(&app ; Tally2* t) {
		t.total = 3;
	};
	test::@check(app.entities.slots[h.index].dirty, "notified");
	test::eq(h.get(&app)!!.total, 3);
}

struct Tally2 {
	int total;
}

fn void Tally2.render(&self, Cx* cx) => cx.box({ .w = 1, .h = 1 });
