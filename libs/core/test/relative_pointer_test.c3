module qbui::relative_pointer_test;
import qbui;

// A box that captures the pointer when pressed and adds up how far it moves.
struct Dragger {
	float moved_x, moved_y;
}

fn void Dragger.use_pointer(&self, Cx* cx, PointerEvent e) {
	switch (e.kind) {
		case POINTER_DOWN:
			cx.capture_pointer();
		case POINTER_MOVE:
			self.moved_x += e.dx;
			self.moved_y += e.dy;
		default:
	}
}

fn void Dragger.render(&self, Cx* cx) {
	cx.box(
		{ .w = 100, .h = 100 },
		cx.on_pointer_down(&Dragger.use_pointer),
		cx.on_pointer_move(&Dragger.use_pointer),
		cx.on_pointer_up(&Dragger.use_pointer)
	);
}

module qbui::relative_pointer_test @test;
import qbui, qbui::entity, qbui::stub;

fn void a_captured_drag_gets_deltas_past_the_edge_and_the_pointer_shows_again_when_it_ends() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Dragger} h = entity::create(&app, (Dragger) { });
	stub::Stub s = { };
	app.set_platform(&s);
	app.add_window(&s, h.index, h.generation);
	app.step(200, 100);
	Dragger* d = h.get(&app)!!;

	app.pointer({ .kind = POINTER_MOVE, .x = 40, .y = 50 });
	app.pointer({ .kind = POINTER_DOWN, .x = 50, .y = 50, .button = qbui::LEFT_BUTTON });
	app.step(200, 100);
	test::@check(s.relative, "the pointer is hidden and relative");
	d.moved_x = d.moved_y = 0; // the hover before the press moved it too

	// the backend keeps the hidden pointer where it was and reports how far it moved, as far as it likes
	app.pointer({ .kind = POINTER_MOVE, .x = 50, .y = 50, .dx = 30, .dy = -5 });
	app.pointer({ .kind = POINTER_MOVE, .x = 50, .y = 50, .dx = 5000, .dy = 0 });
	app.step(200, 100);
	test::eq(d.moved_x, 5030f);
	test::eq(d.moved_y, -5f);

	app.pointer({ .kind = POINTER_UP, .x = 50, .y = 50, .button = qbui::LEFT_BUTTON });
	app.step(200, 100);
	test::@check(!s.relative, "the pointer shows again");
	test::eq(s.relative_calls, 2);

	// outside a capture a move's delta comes from the positions
	app.pointer({ .kind = POINTER_MOVE, .x = 60, .y = 70 });
	app.step(200, 100);
	test::eq(d.moved_x, 5040f);
	test::eq(d.moved_y, 15f);
	test::@check(!s.relative, "a move alone does not capture");
}
