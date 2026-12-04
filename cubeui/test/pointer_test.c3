module cubeui::pointer_test @test;
import cubeui, cubeui::entity;

enum Act {
	CLICK,
	RIGHT,
	DOUBLE,
	ENTER_OUTER,
	LEAVE_OUTER,
	ENTER_INNER,
	LEAVE_INNER
}

struct Pad {
	int[7] count;
}

fn void Pad.update(&self, Cx* cx, Act act) => self.count[act.ordinal]++;

// the outer box covers 0..50 and the inner one 10..40; 60.. is outside both
fn void Pad.render(&self, Cx* cx) {
	entity::Handle{Pad} me = entity::current(cx);
	cx.@div({ .align = START }) {
		cx.@div({ .w = 50, .h = 50, .p = 10 }) {
			cx.on_click(me, Act.CLICK);
			cx.on_right_click(me, Act.RIGHT);
			cx.on_double_click(me, Act.DOUBLE);
			cx.on_enter(me, Act.ENTER_OUTER);
			cx.on_leave(me, Act.LEAVE_OUTER);
			cx.@div({ .w = 30, .h = 30 }) {
				cx.on_enter(me, Act.ENTER_INNER);
				cx.on_leave(me, Act.LEAVE_INNER);
			};
		};
	};
}

macro Pad* @open(App* app) {
	app.init(mem);
	entity::Handle{Pad} h = entity::create(app, { });
	app.frame();
	@lay_out(app);
	return h.get(app)!!;
}

macro void @lay_out(App* app) {
	@pool() {
		cubeui::layout(app.root_tree(), 200, 100, tmem);
	};
}

macro void press(App* app, uint button, float x, uint clicks = 1) {
	app.pointer({ .kind = POINTER_DOWN, .x = x, .y = 5, .button = button, .clicks = clicks });
	app.pointer({ .kind = POINTER_UP, .x = x, .y = 5, .button = button, .clicks = clicks });
}

fn void a_render_between_press_and_release_keeps_the_click() {
	App app;
	defer app.free();
	Pad* pad = @open(&app);

	app.pointer({ .kind = POINTER_DOWN, .x = 5, .y = 5, .button = 1 });
	app.entities.slots[0].dirty = true;
	app.frame(); // a new tree, with new elements
	@lay_out(&app);
	app.pointer({ .kind = POINTER_UP, .x = 5, .y = 5, .button = 1 });
	app.frame();

	test::eq(pad.count[Act.CLICK.ordinal], 1);
}

fn void right_and_double_clicks_send_their_own_messages() {
	App app;
	defer app.free();
	Pad* pad = @open(&app);

	press(&app, 3, 5);
	app.frame();
	test::eq(pad.count[Act.RIGHT.ordinal], 1);
	test::eq(pad.count[Act.CLICK.ordinal], 0);

	press(&app, 1, 5);
	press(&app, 1, 5, 2);
	app.frame();
	test::eq(pad.count[Act.CLICK.ordinal], 2);
	test::eq(pad.count[Act.DOUBLE.ordinal], 1);

	press(&app, 3, 100); // outside
	press(&app, 2, 5); // the middle button has no handler
	app.frame();
	test::eq(pad.count[Act.RIGHT.ordinal], 1);
}

fn void entering_and_leaving_send_messages_once() {
	App app;
	defer app.free();
	Pad* pad = @open(&app);

	app.pointer({ .kind = POINTER_MOVE, .x = 5, .y = 5 }); // onto the outer box
	app.pointer({ .kind = POINTER_MOVE, .x = 6, .y = 5 });
	app.pointer({ .kind = POINTER_MOVE, .x = 20, .y = 20 }); // into the inner one, still in the outer
	app.frame();
	test::eq(pad.count[Act.ENTER_OUTER.ordinal], 1);
	test::eq(pad.count[Act.ENTER_INNER.ordinal], 1);
	test::eq(pad.count[Act.LEAVE_OUTER.ordinal], 0);

	app.pointer({ .kind = POINTER_MOVE, .x = 100, .y = 5 }); // off both
	app.frame();
	test::eq(pad.count[Act.LEAVE_INNER.ordinal], 1);
	test::eq(pad.count[Act.LEAVE_OUTER.ordinal], 1);
}
