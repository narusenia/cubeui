module cubeui::event_handler_test @test;
import cubeui, cubeui::entity, text;

struct Canvas {
	PointerEvent[8] got; // pointer events in arrival order
	int n;
	int downs, moves, ups;
	bool[2] over; // hover of the left and right box
	int hovers;
	ScrollEvent wheel;
	int wheels;
}

fn void Canvas.down(&self, Cx* cx, PointerEvent e) {
	self.got[self.n++] = e;
	self.downs++;
}

fn void Canvas.move(&self, Cx* cx, PointerEvent e) {
	self.got[self.n++] = e;
	self.moves++;
}

fn void Canvas.up(&self, Cx* cx, PointerEvent e) {
	self.got[self.n++] = e;
	self.ups++;
}

fn void Canvas.hovered(&self, Cx* cx, int box, bool over) {
	self.over[box] = over;
	self.hovers++;
}

fn void Canvas.wheel_at(&self, Cx* cx, ScrollEvent e) {
	self.wheel = e;
	self.wheels++;
}

// a drawing box at 0..50, a hover box at 60..90 with a smaller one at 70..80 inside, and a wheel box at 100..150
fn void Canvas.render(&self, Cx* cx) {
	cx.@div({ .align = START, .gap = 10 }) {
		cx.box(
			{ .w = 50, .h = 50 },
			cx.on_pointer_down(&Canvas.down),
			cx.on_pointer_move(&Canvas.move),
			cx.on_pointer_up(&Canvas.up)
		);
		cx.@div({ .w = 30, .h = 30, .p = 10 }, cx.on_hover(&Canvas.hovered, 0)) {
			cx.box({ .w = 10, .h = 10 }, cx.on_hover(&Canvas.hovered, 1));
		};
		cx.box({ .w = 50, .h = 50 }, cx.on_scroll(&Canvas.wheel_at));
	};
}

macro Canvas* @open(App* app) {
	app.init(mem);
	entity::Handle{Canvas} h = entity::create(app, { });
	app.frame();
	@lay_out(app);
	return h.get(app)!!;
}

macro void @lay_out(App* app) {
	@pool() {
		cubeui::layout(app.root_tree(), 200, 100, tmem);
	};
}

macro void @step(App* app) {
	app.frame();
	@lay_out(app);
}

fn void a_press_keeps_the_moves_and_the_release_outside_the_element() {
	App app;
	defer app.free();
	Canvas* c = @open(&app);

	app.pointer({ .kind = POINTER_DOWN, .x = 10, .y = 20, .button = 1 });
	app.pointer({ .kind = POINTER_MOVE, .x = 120, .y = 30 }); // over the wheel box, which has no move handler
	app.pointer({ .kind = POINTER_UP, .x = 130, .y = 40, .button = 1 });
	app.pointer({ .kind = POINTER_MOVE, .x = 130, .y = 40 }); // after the release: not this element's
	@step(&app);

	test::eq(c.downs, 1);
	test::eq(c.moves, 1);
	test::eq(c.ups, 1);
	test::eq(c.got[0].x, 10);
	test::eq(c.got[0].y, 20);
	test::eq(c.got[1].x, 120); // from the drawing box's corner, at 0,0
	test::eq(c.got[2].kind, EventKind.POINTER_UP);
}

fn void moves_without_a_press_go_to_the_element_under_the_pointer() {
	App app;
	defer app.free();
	Canvas* c = @open(&app);

	app.pointer({ .kind = POINTER_MOVE, .x = 5, .y = 5 });
	app.pointer({ .kind = POINTER_MOVE, .x = 65, .y = 5 }); // over the hover box, which has no move handler
	@step(&app);

	test::eq(c.moves, 1);
}

fn void hovering_runs_with_true_on_entering_and_false_on_leaving() {
	App app;
	defer app.free();
	Canvas* c = @open(&app);

	app.pointer({ .kind = POINTER_MOVE, .x = 75, .y = 15 }); // into both hover boxes
	@step(&app);
	test::eq(c.hovers, 2);
	test::eq(c.over[0], true);
	test::eq(c.over[1], true);

	app.pointer({ .kind = POINTER_MOVE, .x = 62, .y = 2 }); // still in the outer one only
	@step(&app);
	test::eq(c.hovers, 3);
	test::eq(c.over[0], true);
	test::eq(c.over[1], false);

	app.pointer({ .kind = POINTER_MOVE, .x = 190, .y = 90 });
	@step(&app);
	test::eq(c.over[0], false);
}

fn void the_wheel_goes_to_the_handler_from_its_corner() {
	App app;
	defer app.free();
	Canvas* c = @open(&app);

	test::eq(app.scroll({ .kind = SCROLL, .x = 110, .y = 20, .dy = 30 }), true);
	@step(&app);

	test::eq(c.wheels, 1);
	test::eq(c.wheel.dy, 30);
	test::eq(c.wheel.x, 10); // the wheel box starts at 100
	test::eq(c.wheel.y, 20);
}

struct Feed {
	int wheels;
	Scroll scroll;
}

fn void Feed.wheel_at(&self, Cx* cx, ScrollEvent e) => self.wheels++;

// a scroll region whose first row takes the wheel
fn void Feed.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN, .w = 100, .h = 50, .scroll = &self.scroll }) {
		cx.box({ .h = 40 }, cx.on_scroll(&Feed.wheel_at));
		cx.box({ .h = 400 });
	};
}

fn void a_wheel_handler_keeps_the_scroll_region_around_it_still() {
	App app;
	defer app.free();
	app.init(mem);
	entity::Handle{Feed} h = entity::create(&app, { });
	@step(&app);

	test::eq(app.scroll({ .kind = SCROLL, .x = 10, .y = 10, .dy = 30 }), true);
	@step(&app);
	test::eq(h.get(&app)!!.wheels, 1);
	test::eq(h.get(&app)!!.scroll.y, 0);

	test::eq(app.scroll({ .kind = SCROLL, .x = 10, .y = 45, .dy = 30 }), true); // below the row
	test::eq(h.get(&app)!!.scroll.y, 30);
}
