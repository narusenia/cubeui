module qbui::message_test @test;
import qbui, qbui::entity;

enum CounterMsg {
	INC,
	DEC
}
struct Counter {
	int count;
	int renders;
}
fn void Counter.update(&self, Cx* cx, CounterMsg msg) {
	switch (msg) {
		case INC: self.count++;
		case DEC: self.count--;
	}
}
fn void Counter.render(&self, Cx* cx) => self.renders++;

fn void messages_update_and_rerender() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Counter} h = entity::create(&app, { });
	app.frame();

	h.send(&app, CounterMsg.INC);
	h.send(&app, CounterMsg.INC);
	h.send(&app, CounterMsg.DEC);
	test::eq(h.get(&app)!!.count, 0); // nothing runs until the frame

	app.frame();
	test::eq(h.get(&app)!!.count, 1);
	test::eq(h.get(&app)!!.renders, 2);
}

struct Recorder {
	int[8] log;
	int n;
}
fn void Recorder.update(&self, Cx* cx, int msg) {
	self.log[self.n++] = msg;
	if (msg != 1) return;

	entity::Handle{Recorder} me = entity::current(cx);
	me.send(cx, 2); // sent to itself while updating: queued, not re-entered
	me.send(cx, 3);
}

fn void reentrant_sends_are_queued_in_order() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Recorder} h = entity::create(&app, { });

	h.send(&app, 1);
	h.send(&app, 4);
	app.frame();

	Recorder* r = h.get(&app)!!;
	test::eq(r.n, 4);
	test::eq(r.log[:4], (int[]) { 1, 4, 2, 3 });
}

fn void messages_to_released_entities_are_dropped() {
	@assert_leak() {
		App app;
		app.init(mem);
		entity::Handle{Counter} h = entity::create(&app, { });
		h.send(&app, CounterMsg.INC);
		h.release(&app)!!;
		app.frame();

		app.free();
	};
}

// Counts its renders; a click on its box sends INC to itself, a right click DEC, which changes nothing shown.
struct Clicker {
	int count;
	int skipped;
	int renders;
}

fn void Clicker.update(&self, Cx* cx, CounterMsg msg) {
	if (msg == DEC) {
		self.skipped++;
		cx.skip_render();
		return;
	}
	self.count++;
}

fn void Clicker.render(&self, Cx* cx) {
	self.renders++;
	cx.@div({ .w = 50, .h = 50 }, cx.on_click(CounterMsg.INC), cx.on_right_click(CounterMsg.DEC)) {
	};
}

fn void a_handler_without_a_handle_goes_to_the_entity_rendering() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Clicker} h = entity::create(&app, { });
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 100, 100, tmem);
	};

	foreach (button : (uint[]) { qbui::LEFT_BUTTON, 3 }) {
		app.pointer({ .kind = POINTER_DOWN, .x = 10, .y = 10, .button = button, .clicks = 1 });
		app.pointer({ .kind = POINTER_UP, .x = 10, .y = 10, .button = button, .clicks = 1 });
		app.frame();
		@pool() {
			qbui::layout(app.root_tree(), 100, 100, tmem); // the INC rendered a new tree
		};
	}
	test::eq(h.get(&app)!!.count, 1);
	test::eq(h.get(&app)!!.skipped, 1);
	test::eq(h.get(&app)!!.renders, 2); // the first render and the one after INC; DEC skipped it
}

enum Side {
	LEFT,
	RIGHT
}

// Handlers that are methods: a click toggles `on`, a right click moves to the right.
struct Toggle {
	bool on;
	Side side;
	int renders;
}

fn void Toggle.flip(&self, Cx* cx) => self.on = !self.on;
fn void Toggle.move(&self, Cx* cx, Side side) => self.side = side;

fn void Toggle.render(&self, Cx* cx) {
	self.renders++;
	cx.@div({ .w = 50, .h = 50 }, cx.on_click(&Toggle.flip), cx.on_right_click(&Toggle.move, RIGHT)) {
	};
}

fn void methods_are_handlers_with_or_without_an_argument() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Toggle} h = entity::create(&app, { });
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 100, 100, tmem);
	};

	foreach (button : (uint[]) { qbui::LEFT_BUTTON, 3 }) {
		app.pointer({ .kind = POINTER_DOWN, .x = 10, .y = 10, .button = button, .clicks = 1 });
		app.pointer({ .kind = POINTER_UP, .x = 10, .y = 10, .button = button, .clicks = 1 });
		app.frame();
		@pool() {
			qbui::layout(app.root_tree(), 100, 100, tmem);
		};
	}
	Toggle* t = h.get(&app)!!;
	test::@check(t.on);
	test::eq(t.side, Side.RIGHT);
	test::eq(t.renders, 3); // a method handler renders the entity again too
}

// Keeps a total that a Pad's buttons add to through methods.
struct Tally {
	int total;
}

fn void Tally.bump(&self, Cx* cx) => self.total++;

fn void Tally.add(&self, Cx* cx, int n) => self.total += n;

// Two boxes whose clicks run methods of another entity, its Tally.
struct Pad {
	entity::Handle{Tally} tally;
}

fn void Pad.render(&self, Cx* cx) {
	cx.@div({ .flex = ROW }) {
		cx.box({ .w = 10, .h = 10 }, cx.on_click(self.tally, &Tally.bump));
		cx.box({ .w = 10, .h = 10 }, cx.on_click(self.tally, &Tally.add, 5));
	};
}

fn void a_handler_runs_a_method_of_another_entity() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Tally} tally = entity::create(&app, (Tally) { });
	entity::Handle{Pad} pad = entity::create(&app, (Pad) { tally });
	app.set_root(pad);
	foreach (x : (float[]) { 5, 15 }) {
		app.frame();
		@pool() {
			qbui::layout(app.root_tree(), 100, 100, tmem);
		};
		app.pointer({ .kind = POINTER_DOWN, .x = x, .y = 5, .button = qbui::LEFT_BUTTON, .clicks = 1 });
		app.pointer({ .kind = POINTER_UP, .x = x, .y = 5, .button = qbui::LEFT_BUTTON, .clicks = 1 });
		app.frame();
	}
	test::eq(tally.get(&app)!!.total, 6);
}

fn void a_method_handler_with_an_empty_handle_renders_and_sends_nothing() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Pad} pad = entity::create(&app, (Pad) { }); // its tally handle is zero, pointing at the pad's slot
	app.set_root(pad);
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 100, 100, tmem);
	};
	app.pointer({ .kind = POINTER_DOWN, .x = 5, .y = 5, .button = qbui::LEFT_BUTTON, .clicks = 1 });
	app.pointer({ .kind = POINTER_UP, .x = 5, .y = 5, .button = qbui::LEFT_BUTTON, .clicks = 1 });
	app.frame();
}
