module qbui::pointer_test @test;
import qbui, qbui::entity, qbui::stub, text;

enum Act {
	CLICK,
	RIGHT,
	DOUBLE,
	ENTER_OUTER,
	LEAVE_OUTER,
	ENTER_INNER,
	LEAVE_INNER,
	MIDDLE
}

struct Pad {
	int[8] count;
}

fn void Pad.update(&self, Cx* cx, Act act) => self.count[act.ordinal]++;

// the outer box covers 0..50 and the inner one 10..40; 60.. is outside both
fn void Pad.render(&self, Cx* cx) {
	entity::Handle{Pad} me = entity::current(cx);
	cx.@div({ .align = START }) {
		cx.@div(
			{ .w = 50, .h = 50, .p = 10 },
			cx.on_click(me, Act.CLICK),
			cx.on_right_click(me, Act.RIGHT),
			cx.on_middle_click(me, Act.MIDDLE),
			cx.on_double_click(me, Act.DOUBLE),
			cx.on_enter(me, Act.ENTER_OUTER),
			cx.on_leave(me, Act.LEAVE_OUTER)
		) {
			cx.@div({ .w = 30, .h = 30 }, cx.on_enter(me, Act.ENTER_INNER), cx.on_leave(me, Act.LEAVE_INNER)) {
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
		qbui::layout(app.root_tree(), 200, 100, tmem);
	};
}

// A frame as a window runs it: messages are delivered, entities render again, and the new tree is laid out.
macro void @step(App* app) {
	app.frame();
	@lay_out(app);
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

fn void right_middle_and_double_clicks_send_their_own_messages() {
	App app;
	defer app.free();
	Pad* pad = @open(&app);

	press(&app, 3, 5);
	@step(&app);
	test::eq(pad.count[Act.RIGHT.ordinal], 1);
	test::eq(pad.count[Act.CLICK.ordinal], 0);

	press(&app, 1, 5);
	press(&app, 1, 5, 2);
	@step(&app);
	test::eq(pad.count[Act.CLICK.ordinal], 2);
	test::eq(pad.count[Act.DOUBLE.ordinal], 1);

	press(&app, 3, 100); // outside
	press(&app, 2, 5);
	@step(&app);
	test::eq(pad.count[Act.RIGHT.ordinal], 1);
	test::eq(pad.count[Act.MIDDLE.ordinal], 1);
	test::eq(pad.count[Act.CLICK.ordinal], 2);
}

fn void entering_and_leaving_send_messages_once() {
	App app;
	defer app.free();
	Pad* pad = @open(&app);

	app.pointer({ .kind = POINTER_MOVE, .x = 5, .y = 5 }); // onto the outer box
	app.pointer({ .kind = POINTER_MOVE, .x = 6, .y = 5 });
	app.pointer({ .kind = POINTER_MOVE, .x = 20, .y = 20 }); // into the inner one, still in the outer
	@step(&app);
	test::eq(pad.count[Act.ENTER_OUTER.ordinal], 1);
	test::eq(pad.count[Act.ENTER_INNER.ordinal], 1);
	test::eq(pad.count[Act.LEAVE_OUTER.ordinal], 0);

	app.pointer({ .kind = POINTER_MOVE, .x = 100, .y = 5 }); // off both
	@step(&app);
	test::eq(pad.count[Act.LEAVE_INNER.ordinal], 1);
	test::eq(pad.count[Act.LEAVE_OUTER.ordinal], 1);
}

struct Links {
	int unused;
}

// a link at 0..50 holding a text field at 10..40; 60.. is plain
fn void Links.render(&self, Cx* cx) {
	cx.@div({ .align = START }) {
		cx.@div({ .w = 50, .h = 50, .p = 10, .cursor = POINTER }) {
			cx.@div({ .w = 30, .h = 30, .cursor = TEXT }) {
			};
		};
	};
}

fn void the_cursor_follows_the_hovered_element_and_its_ancestors() {
	App app;
	app.init(mem);
	defer app.free();
	Stub backend;
	app.add_window(&backend, 0, 0);
	entity::create{Links}(&app, { });
	@step(&app);

	app.pointer({ .kind = POINTER_MOVE, .x = 5, .y = 5 });
	app.pointer({ .kind = POINTER_MOVE, .x = 6, .y = 6 }); // the same element: nothing to tell
	app.pointer({ .kind = POINTER_MOVE, .x = 20, .y = 20 });
	app.pointer({ .kind = POINTER_MOVE, .x = 100, .y = 5 });

	test::eq(backend.cursors, 3);
	test::@check(backend.shown[0] == POINTER && backend.shown[1] == TEXT && backend.shown[2] == DEFAULT);
}


struct Pressable {
	int clicks;
}

fn void Pressable.update(&self, Cx* cx, Act act) => self.clicks++;

fn void Pressable.render(&self, Cx* cx) {
	cx.@div({ .align = START }) {
		cx.@div(
			{ .w = 50, .h = 50, .bg = qbui::rgb(0x000000), .pressed = { .bg = qbui::rgb(0xff0000) } },
			cx.on_click(Act.CLICK)
		) {
		};
	};
}

fn void a_held_press_shows_pressed_colors_while_over_the_element() {
	App app;
	app.init(mem);
	defer app.free();
	entity::create{Pressable}(&app, { });
	@step(&app);

	app.pointer({ .kind = POINTER_DOWN, .x = 5, .y = 5, .button = qbui::LEFT_BUTTON });
	Element* pressed = app.pressed_element();
	test::@check(pressed != null);
	test::eq(pressed.state_colors(app.window.hovered, pressed).bg.r, 255);
	app.pointer({ .kind = POINTER_MOVE, .x = 100, .y = 5 }); // off it: not pressed, but still a click if it comes back
	test::eq(app.pressed_element(), null);
	app.pointer({ .kind = POINTER_MOVE, .x = 5, .y = 5 });
	test::@check(app.pressed_element() != null);
	app.pointer({ .kind = POINTER_UP, .x = 5, .y = 5, .button = qbui::LEFT_BUTTON });
	test::eq(app.pressed_element(), null);
}

// A child moved past its parent's right edge, in a parent that cuts and one that does not.
struct Spill {
	bool clip;
}

fn void Spill.render(&self, Cx* cx) {
	cx.@div({ .align = START }) {
		cx.@div({ .w = 20, .h = 20, .clip = self.clip }) {
			cx.box({ .w = 20, .h = 20, .x = 30 });
		};
	};
}

fn void a_child_outside_its_parent_is_hit_unless_the_parent_clips() {
	foreach (clip : (bool[]) { false, true }) {
		App app;
		app.init(mem);
		defer app.free();
		entity::create{Spill}(&app, { .clip = clip });
		@step(&app);
		Element* hit = qbui::hit_test(app.root_tree(), 40, 5);
		Element* spill = app.root_tree().first_child.first_child;
		test::eq(hit == spill, !clip);
	}
}

// A plain box with pressed colors and no handler.
struct Plain {
	int unused;
}

fn void Plain.render(&self, Cx* cx) {
	cx.@div({ .align = START }) {
		cx.box({ .w = 50, .h = 50, .pressed = { .bg = qbui::rgb(0xff0000) } });
	};
}

fn void pressed_colors_need_no_handler_and_survive_other_buttons() {
	App app;
	app.init(mem);
	defer app.free();
	entity::create{Plain}(&app, { });
	@step(&app);

	app.pointer({ .kind = POINTER_DOWN, .x = 5, .y = 5, .button = qbui::LEFT_BUTTON });
	Element* pressed = app.pressed_element();
	test::@check(pressed == app.root_tree().first_child);
	app.pointer({ .kind = POINTER_DOWN, .x = 5, .y = 5, .button = qbui::RIGHT_BUTTON });
	app.pointer({ .kind = POINTER_UP, .x = 5, .y = 5, .button = qbui::RIGHT_BUTTON });
	test::@check(app.pressed_element() == pressed, "the right button leaves the left press alone");
	app.pointer({ .kind = POINTER_UP, .x = 5, .y = 5, .button = qbui::LEFT_BUTTON });
	test::eq(app.pressed_element(), null);
}

struct Vanishing {
	bool gone;
	int left;
}

fn void Vanishing.update(&self, Cx* cx, Act act) => self.left++;

fn void Vanishing.render(&self, Cx* cx) {
	entity::Handle{Vanishing} me = entity::current(cx);
	cx.@div({ .align = START }) {
		if (!self.gone) cx.box({ .w = 30, .h = 30 }, cx.on_leave(me, Act.LEAVE_INNER));
	};
}

fn void an_element_that_leaves_the_tree_under_the_pointer_sends_its_leave() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Vanishing} h = entity::create(&app, { });
	@step(&app);
	app.pointer({ .kind = POINTER_MOVE, .x = 5, .y = 5 });
	@step(&app);

	Vanishing* v = h.get(&app)!!;
	v.gone = true;
	(void)h.notify(&app);
	@step(&app);
	app.pointer({ .kind = POINTER_MOVE, .x = 6, .y = 5 });
	@step(&app);
	test::eq(v.left, 1);
}
