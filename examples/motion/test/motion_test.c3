module motion::motion_test;
import qbui;

// The first element `w` by `h` pixels, depth first.
fn Element* find_size(Element* e, float w, float h) {
	if (e.rect.w == w && e.rect.h == h) return e;
	for (Element* c = e.first_child; c; c = c.next) {
		Element* found = find_size(c, w, h);
		if (found) return found;
	}
	return null;
}

module motion::motion_test @test;
import motion, qbui, qbui::kit, qbui::entity, std::time, std::math;

fn void playing_moves_the_ball_along_the_curves_and_an_edit_moves_it_at_once() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
	app.set_time((Duration)0);
	entity::Handle{Motion} h = entity::create(&app, motion::new_motion(&app));
	app.set_root(h);
	app.step(760, 680);
	Motion* m = h.get(&app)!!;

	app.click_element(qbui::find_text(app.root_tree(), "Play"));
	app.step();
	test::@check(m.playing);
	for (Duration at = (Duration)0; at <= time::SEC; at += 16 * time::MS) {
		app.set_time(at);
		app.step();
	}
	test::@check(math::abs(m.time - 1) < 0.02, "%f seconds in", m.time);
	kit::CurveEditor* editor = m.editor.get(&app)!!;
	test::eq(editor.playhead, m.time);

	// the ball is where the curves say
	Element* stage = find_size(app.root_tree(), motion::STAGE_W, motion::STAGE_H);
	Element* ball = find_size(stage, motion::BALL, motion::BALL);
	double[2] at = motion::ball_at(&editor.edit, m.time);
	test::eq_approx((double)(ball.rect.x - stage.rect.x), at[0], delta: 0.01);
	test::eq_approx((double)(stage.rect.y + motion::STAGE_H - motion::BALL - ball.rect.y), at[1], delta: 0.01);

	app.click_element(qbui::find_text(app.root_tree(), "Pause"));
	app.step();
	test::@check(!m.playing);
	double paused = m.time;
	app.set_time(2 * time::SEC);
	app.step();
	test::eq(m.time, paused);

	// an edit in the curve editor moves the ball while paused
	editor.edit.curves[0].keys[0].value = 100;
	m.editor.notify(&app);
	app.step();
	ball = find_size(stage, motion::BALL, motion::BALL);
	test::eq_approx((double)(ball.rect.x - stage.rect.x), motion::ball_at(&editor.edit, paused)[0], delta: 0.01);
	test::@check((double)(ball.rect.x - stage.rect.x) > at[0] + 10, "the ball moved right");
}
