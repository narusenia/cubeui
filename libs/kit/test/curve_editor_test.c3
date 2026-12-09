module qbui::kit::curve_editor_test;
import qbui, qbui::entity, qbui::kit;

// A curve editor that counts its messages.
struct Host {
	entity::Handle{kit::CurveEditor} editor;
	int changes, commits;
}

fn void Host.changed(&self, Cx* cx) => self.changes++;

fn void Host.committed(&self, Cx* cx) => self.commits++;

fn void Host.render(&self, Cx* cx) {
	self.editor.on_change(cx, cx.handler(&Host.changed));
	self.editor.on_commit(cx, cx.handler(&Host.committed));
	cx.@div({ .flex = COLUMN, .align = START }) {
		cx.view(self.editor);
	};
}

module qbui::kit::curve_editor_test @test;
import qbui, qbui::entity, qbui::kit, std::math;

const float EDGE = kit::RULER + 1; // the view starts after the ruler and the border

fn void keys_are_dragged_added_selected_in_a_box_and_deleted_by_the_pointer_and_keys() {
	App app;
	app.init(mem);
	defer app.free();
	kit::PanZoom view = kit::pan_zoom(100, flip_y: true);
	view.x.offset = -0.5; // time 0 at 50 pixels
	view.y.offset = 2.5; // value 0 at 250 pixels
	kit::CurveEditor ed = kit::curve_editor(
		entity::create(&app, view),
		frame: 0.1,
		value_step: 0.1,
		style: { .w = 400 + kit::RULER + 2, .h = 300 + kit::RULER + 2 } // the border on both sides
	);
	ed.edit.add(
		"x",
		{ 255, 0, 0, 255 },
		kit::headless::keyframe(0, 0, interp: LINEAR),
		kit::headless::keyframe(1, 1, interp: LINEAR),
		kit::headless::keyframe(2, 0, interp: LINEAR)
	);
	Host host = { .editor = entity::create(&app, ed) };
	entity::Handle{Host} h = entity::create(&app, host);
	app.set_root(h);
	app.step();
	kit::CurveEdit* edit = &host.editor.get(&app)!!.edit;

	// the key at 1, 1 is at 150, 150 in the view; a drag of 22, 31 pixels moves it 0.2, -0.3 once snapped
	app.pointer({ .kind = POINTER_DOWN, .x = EDGE + 150, .y = EDGE + 150, .button = qbui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_MOVE, .x = EDGE + 172, .y = EDGE + 181 });
	app.pointer({ .kind = POINTER_UP, .x = EDGE + 172, .y = EDGE + 181, .button = qbui::LEFT_BUTTON });
	app.step();
	test::eq_approx(edit.curves[0].keys[1].time, 1.2, delta: 1e-9);
	test::eq_approx(edit.curves[0].keys[1].value, 0.7, delta: 1e-9);
	test::eq(edit.selected(), (sz)1);
	Host* got = h.get(&app)!!;
	test::eq(got.commits, 1);
	test::@check(got.changes >= 1, "a change on the drag");

	// a double click on the curve at time 0.5 adds a key there
	double value = edit.curves[0].value_at(0.5);
	float y = EDGE + 250 - (float)(value * 100);
	app.pointer({ .kind = POINTER_DOWN, .x = EDGE + 100, .y = y, .button = qbui::LEFT_BUTTON, .clicks = 2 });
	app.pointer({ .kind = POINTER_UP, .x = EDGE + 100, .y = y, .button = qbui::LEFT_BUTTON });
	app.step();
	test::eq(edit.curves[0].keys.len(), (sz)4);
	test::eq_approx(edit.curves[0].keys[1].time, 0.5, delta: 1e-9);
	test::eq(got.commits, 2);

	// a box over the whole view selects every key, and Delete deletes them
	app.pointer({ .kind = POINTER_DOWN, .x = EDGE + 5, .y = EDGE + 5, .button = qbui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_MOVE, .x = EDGE + 395, .y = EDGE + 295 });
	app.step();
	test::eq(edit.selected(), (sz)0); // the box selects when it is let go
	app.pointer({ .kind = POINTER_UP, .x = EDGE + 395, .y = EDGE + 295, .button = qbui::LEFT_BUTTON });
	app.step();
	test::eq(edit.selected(), (sz)4);
	test::eq(got.commits, 2); // selecting changes no key
	app.key({ .kind = KEY_DOWN, .key = Key.DELETE });
	app.step();
	test::eq(edit.curves[0].keys.len(), (sz)0);
	test::eq(got.commits, 3);
}
