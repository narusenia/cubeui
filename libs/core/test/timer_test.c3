module qbui::timer_test @test;
import qbui, qbui::entity, std::time;

enum Tick {
	A,
	B,
}

struct Clockwork {
	int a, b;
	Tick last;
}

fn void Clockwork.update(&self, Cx* cx, Tick msg) {
	if (msg == A) self.a++;
	if (msg == B) self.b++;
	self.last = msg;
}

alias ClockworkHandle = entity::Handle{Clockwork};

macro void at(App* app, long ms) {
	app.set_time((Duration)ms * time::MS);
	app.frame();
}

fn void a_delayed_message_arrives_once_at_its_time() {
	App app;
	app.init(mem);
	defer app.free();
	app.set_time((Duration)0);
	ClockworkHandle h = entity::create(&app, (Clockwork) { });

	h.send_after(&app, 100 * time::MS, Tick.A);
	at(&app, 99);
	test::eq(h.get(&app)!!.a, 0);
	test::eq(app.wait_ms(), 1);
	at(&app, 100);
	test::eq(h.get(&app)!!.a, 1);
	at(&app, 300);
	test::eq(h.get(&app)!!.a, 1);
	test::eq(app.wait_ms(), -1);
}

fn void a_repeating_timer_skips_missed_intervals() {
	App app;
	app.init(mem);
	defer app.free();
	app.set_time((Duration)0);
	ClockworkHandle h = entity::create(&app, (Clockwork) { });

	h.send_every(&app, 50 * time::MS, Tick.A);
	at(&app, 50);
	at(&app, 100);
	test::eq(h.get(&app)!!.a, 2);
	at(&app, 260);
	test::eq(h.get(&app)!!.a, 3);
	test::eq(app.wait_ms(), 40);
}

fn void cancelled_timers_send_nothing() {
	App app;
	app.init(mem);
	defer app.free();
	app.set_time((Duration)0);
	ClockworkHandle h = entity::create(&app, (Clockwork) { });

	TimerId id = h.send_every(&app, 10 * time::MS, Tick.A);
	at(&app, 10);
	app.cancel_timer(id);
	at(&app, 100);
	test::eq(h.get(&app)!!.a, 1);
}

fn void due_timers_arrive_earliest_first() {
	App app;
	app.init(mem);
	defer app.free();
	app.set_time((Duration)0);
	ClockworkHandle h = entity::create(&app, (Clockwork) { });

	h.send_after(&app, 20 * time::MS, Tick.B);
	h.send_after(&app, 10 * time::MS, Tick.A);
	at(&app, 30);
	test::eq(h.get(&app)!!.a, 1);
	test::eq(h.get(&app)!!.b, 1);
	test::eq(h.get(&app)!!.last, Tick.B);
}

fn void timers_of_released_entities_end() {
	App app;
	app.init(mem);
	defer app.free();
	app.set_time((Duration)0);
	ClockworkHandle h = entity::create(&app, (Clockwork) { });

	h.send_every(&app, 10 * time::MS, Tick.A);
	h.release(&app)!!;
	at(&app, 10);
	test::eq(app.wait_ms(), -1);
}

fn void cx_timers_send_to_the_entity_of_the_context() {
	App app;
	app.init(mem);
	defer app.free();
	app.set_time((Duration)0);
	ClockworkHandle h = entity::create(&app, (Clockwork) { });
	Cx cx = { .app = &app, .entity = h.index }; // as update gets it

	cx.send_after(100 * time::MS, Tick.B);
	TimerId every = cx.send_every(50 * time::MS, Tick.A);
	at(&app, 50);
	at(&app, 100);
	test::eq(h.get(&app)!!.a, 2);
	test::eq(h.get(&app)!!.b, 1);
	cx.cancel_timer(every);
	at(&app, 200);
	test::eq(h.get(&app)!!.a, 2);
}
