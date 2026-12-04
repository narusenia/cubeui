module cubeui::message_test @test;
import cubeui, cubeui::entity;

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

	cx.notify();
}
fn void Counter.render(&self, Cx* cx) => self.renders++;

fn void messages_update_and_rerender() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Counter} h = entity::create(&app.entities, { });
	app.frame();

	h.send(&app, CounterMsg.INC);
	h.send(&app, CounterMsg.INC);
	h.send(&app, CounterMsg.DEC);
	test::eq(h.get(&app.entities)!!.count, 0); // nothing runs until the frame

	app.frame();
	test::eq(h.get(&app.entities)!!.count, 1);
	test::eq(h.get(&app.entities)!!.renders, 2);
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
	entity::Handle{Recorder} h = entity::create(&app.entities, { });

	h.send(&app, 1);
	h.send(&app, 4);
	app.frame();

	Recorder* r = h.get(&app.entities)!!;
	test::eq(r.n, 4);
	test::eq(r.log[:4], (int[]) { 1, 4, 2, 3 });
}

fn void messages_to_released_entities_are_dropped() {
	@assert_leak() {
		App app;
		app.init(mem);
		entity::Handle{Counter} h = entity::create(&app.entities, { });
		h.send(&app, CounterMsg.INC);
		h.release(&app.entities)!!;
		app.frame();

		app.free();
	};
}
