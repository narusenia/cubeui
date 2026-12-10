module qbui::coroutine_helpers;
import qbui, synx, std::thread, std::time;

fn int square(int n) {
	thread::sleep(5 * time::MS);
	return n * n;
}

// Waits for a worker, then for a timer, setting the signal after each.
struct Loader {
	Signal{int} stage;
	bool started;
}

fn void? Loader.load(&self, Cx* cx) {
	self.stage.set(cx, qbui::work(&square, 7)!);
	synx::sleep(100 * time::MS)!;
	self.stage.set(cx, -1);
}

fn void Loader.render(&self, Cx* cx) {
	if (!self.started) {
		self.started = true;
		(void)cx.go(&Loader.load);
	}
	cx.textf("%d", self.stage.get(cx));
}

fn int slow(int n) {
	thread::sleep(50 * time::MS);
	return n;
}

int waiter_defers;
int waiter_resumed;

struct Waiter {
	bool started;
}

fn void? Waiter.wait(&self, Cx* cx) {
	defer waiter_defers++;
	qbui::work(&slow, 1)!;
	waiter_resumed++;
}

fn void Waiter.render(&self, Cx* cx) {
	if (!self.started) {
		self.started = true;
		(void)cx.go(&Waiter.wait);
	}
	cx.box({ .w = 10, .h = 10 });
}

int loads_finished;

// Waits on the App's time before it squares, as a load from a server would.
fn int? slow_square(int n) {
	synx::sleep(100 * time::MS)!;
	loads_finished++;
	return n * n;
}

struct SlowSquare {
	Signal{int} n;
	int shown;
	bool loading;
}

fn int SlowSquare.input(&self, Cx* cx) => self.n.get(cx);

fn void SlowSquare.render(&self, Cx* cx) {
	int? value = cx.resource(&SlowSquare.input, &slow_square, on: COROUTINE);
	self.loading = @catch(value) == qbui::LOADING;
	if (try value) self.shown = value;
	cx.box({ .w = 10, .h = 10 });
}

int sleeper_defers;

// Sleeps until cancelled; its defer releases `other` when it is set.
struct Sleeper {
	Handle{Sleeper} other;
	bool releases;
	bool started;
}

fn void? Sleeper.sleep(&self, Cx* cx) {
	defer {
		sleeper_defers++;
		if (self.releases) (void)self.other.release(cx);
	}
	synx::sleep(time::SEC)!;
}

fn void? Sleeper.sleep_too(&self, Cx* cx) {
	defer sleeper_defers++;
	synx::sleep(time::SEC)!;
}

fn void Sleeper.render(&self, Cx* cx) {
	if (!self.started) {
		self.started = true;
		(void)cx.go(&Sleeper.sleep);
		(void)cx.go(&Sleeper.sleep_too);
	}
	cx.box({ .w = 10, .h = 10 });
}

module qbui::coroutine_test @test;
import qbui, qbui::coroutine_helpers, std::thread, std::time;

fn void a_coroutine_waits_for_a_worker_and_a_timer_and_sets_a_signal_after_each() {
	App app;
	app.init(mem);
	defer app.free();
	app.set_time((Duration)0);
	Handle{Loader} h = qbui::create(&app, (Loader) { .stage = qbui::signal(&app, 0) });
	app.frame();
	Loader* l = h.get(&app);
	int frames;
	for (; frames < 200 && l.stage.peek(&app) == 0; frames++) {
		thread::sleep(time::MS);
		if (app.needs_frame()) app.frame();
	}
	test::eq(l.stage.peek(&app), 49);
	test::@check(frames > 1, "frames went on while the worker ran");
	app.set_time(50 * time::MS);
	app.frame();
	test::eq(l.stage.peek(&app), 49);
	app.set_time(100 * time::MS);
	test::@check(app.needs_frame(), "the coroutine's timer is due");
	app.frame();
	test::eq(l.stage.peek(&app), -1);
}

fn void releasing_the_entity_ends_its_coroutine() {
	App app;
	app.init(mem);
	defer app.free();
	coroutine_helpers::waiter_defers = 0;
	coroutine_helpers::waiter_resumed = 0;
	Handle{Waiter} h = qbui::create(&app, (Waiter) { });
	app.frame();
	app.frame(); // the coroutine starts and waits for the worker
	h.release(&app)!!;
	test::eq(coroutine_helpers::waiter_defers, 1);
	thread::sleep(80 * time::MS); // the worker ends; its result has nobody to come back to
	for (int i = 0; i < 5; i++) app.frame();
	test::eq(coroutine_helpers::waiter_resumed, 0);
	test::eq(coroutine_helpers::waiter_defers, 1);
}

fn void a_resource_loads_on_a_coroutine_that_waits_for_the_apps_time() {
	App app;
	app.init(mem);
	defer app.free();
	app.set_time((Duration)0);
	Handle{SlowSquare} h = qbui::create(&app, (SlowSquare) { .n = qbui::signal(&app, 3) });
	app.frame();
	app.frame();
	SlowSquare* s = h.get(&app);
	test::@check(s.loading);
	s.n.set(&app, 4); // cancels the load of 3
	app.frame();
	app.frame(); // the new load's coroutine starts, and sleeps from 0
	app.set_time(100 * time::MS);
	for (int i = 0; i < 3; i++) app.frame();
	test::@check(!s.loading);
	test::eq(s.shown, 16);
	test::eq(coroutine_helpers::loads_finished, 1);
}

fn void a_coroutine_that_releases_another_entity_as_it_ends_leaves_none_running() {
	App app;
	app.init(mem);
	defer app.free();
	coroutine_helpers::sleeper_defers = 0;
	Handle{Sleeper} b = qbui::create(&app, (Sleeper) { });
	Handle{Sleeper} a = qbui::create(&app, (Sleeper) { .other = b, .releases = true });
	app.frame();
	app.frame(); // the four coroutines start and sleep
	a.release(&app)!!; // a's first coroutine releases b as it ends
	test::eq(coroutine_helpers::sleeper_defers, 4);
	test::@check(!@ok(a.try_get(&app)));
	test::@check(!@ok(b.try_get(&app)));
	test::eq(app.entity_coroutines.len(), 0);
}
