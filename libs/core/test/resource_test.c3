module qbui::resource_helpers;
import qbui, std::thread, std::time;

excuse NEGATIVE;

// runs on a worker: the square of n, slowly for n = 5 so a newer load can pass it
fn int? square(int n) {
	if (n < 0) return NEGATIVE~;
	if (n == 5) thread::sleep(100 * time::MS);
	return n * n;
}

struct Squared {
	Signal{int} n;
	int shown;
	bool negative;
	bool loading;
}

fn int Squared.input(&self, Cx* cx) => self.n.get(cx);

fn void Squared.render(&self, Cx* cx) {
	int? value = cx.resource(&Squared.input, &square);
	self.loading = false;
	self.negative = false;
	if (catch err = value) {
		if (err == qbui::LOADING) {
			self.loading = true;
		} else {
			self.negative = err == NEGATIVE;
		}
	} else {
		self.shown = value;
	}
	cx.box({ .w = 10, .h = 10 });
}

// two resources of one input method
fn String? parity(int n) => n % 2 ? "odd" : "even";

struct SquareParity {
	Signal{int} n;
	int square;
	String parity;
}

fn int SquareParity.input(&self, Cx* cx) => self.n.get(cx);

fn void SquareParity.render(&self, Cx* cx) {
	if (try v = cx.resource(&SquareParity.input, &square)) self.square = v;
	if (try v = cx.resource(&SquareParity.input, &parity)) self.parity = v;
	cx.box({ .w = 10, .h = 10 });
}

module qbui::resource_test @test;
import qbui, qbui::entity, qbui::resource_helpers, std::thread, std::time;

macro void settle(App* app) {
	for (int i = 0; i < 200 && app.needs_frame() || i < 3; i++) {
		app.frame();
		thread::sleep(2 * time::MS);
	}
}

fn void a_resource_loads_then_loads_again_when_its_input_changes() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Squared} h = entity::create(&app, (Squared) { .n = qbui::signal(&app, 3) });
	app.frame();
	Squared* d = h.get(&app)!!;
	test::@check(d.loading);
	settle(&app);
	test::@check(!d.loading);
	test::eq(d.shown, 9);

	d.n.set(&app, -1);
	settle(&app);
	test::@check(d.negative);

	d.n.set(&app, 5); // slow
	app.frame();
	d.n.set(&app, 4); // starts before the slow one ends
	settle(&app);
	thread::sleep(150 * time::MS); // the slow result comes back, older
	settle(&app);
	test::eq(d.shown, 16);
}

fn void a_load_that_ends_in_the_frame_its_input_changes_loads_again() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Squared} h = entity::create(&app, (Squared) { .n = qbui::signal(&app, 3) });
	app.frame();
	Squared* d = h.get(&app)!!;
	thread::sleep(50 * time::MS); // the load of 3 ends; its result waits for the next frame
	d.n.set(&app, 4);
	settle(&app);
	test::eq(d.shown, 16);
}

fn void two_resources_of_one_input_method_are_two() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{SquareParity} h = entity::create(&app, (SquareParity) { .n = qbui::signal(&app, 3) });
	settle(&app);
	SquareParity* p = h.get(&app)!!;
	test::eq(p.square, 9);
	test::eq(p.parity, "odd");
}
