module motion::motion_test;
import qbui, std::math;

// The first element `w` by `h` pixels, depth first.
fn Element* find_size(Element* e, float w, float h) {
	if (e.rect.w == w && e.rect.h == h) return e;
	for (Element* c = e.first_child; c; c = c.next) {
		Element* found = find_size(c, w, h);
		if (found) return found;
	}
	return null;
}

// Whether `stage` shows a ball at `at`, its x and its height above the floor.
fn bool ball_shown(Element* stage, double[2] at) {
	for (Element* c = stage.first_child; c; c = c.next) {
		double x = (double)(c.rect.x - stage.rect.x);
		double height = (double)(stage.rect.y + motion::STAGE_H - motion::BALL - c.rect.y);
		if (math::abs(x - at[0]) < 0.01 && math::abs(height - at[1]) < 0.01) return true;
	}
	return false;
}

fn int balls(Element* stage) {
	int n = 0;
	for (Element* c = stage.first_child; c; c = c.next) n++;
	return n;
}

module motion::motion_test @test;
import motion, qbui, qbui::kit, qbui::entity, std::time, std::math;

macro void @run_to(App* app, Duration from, Duration until) {
	for (Duration at = from; at <= until; at += 16 * time::MS) {
		app.set_time(at);
		app.step();
	}
}

fn void each_layer_bounces_along_the_curves_from_the_start_of_its_clip() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
	app.set_time((Duration)0);
	entity::Handle{Motion} h = entity::create(&app, motion::new_motion(&app));
	app.set_root(h);
	app.step(1360, 720);
	Motion* m = h.get(&app)!!;
	kit::CurveEdit* curves = &m.editor.get(&app)!!.edit;
	kit::TimelineView* tl = m.timeline.get(&app)!!;

	app.click_element(qbui::find_text(app.root_tree(), "Play"));
	app.step();
	@run_to(&app, (Duration)0, 2 * time::SEC);
	test::@check(math::abs(m.time - 2) < 0.02, "%f seconds in", m.time);
	test::eq(tl.edit.playhead, m.time);
	test::eq(m.editor.get(&app)!!.playhead, m.time); // in the time of the red clip, which starts at 0

	// the red ball since 0 and the blue one since 1.5; the green one starts at 3.5
	Element* stage = find_size(app.root_tree(), motion::STAGE_W, motion::STAGE_H);
	test::eq(balls(stage), 2);
	test::@check(ball_shown(stage, motion::ball_at(curves, m.time)), "the red ball");
	test::@check(ball_shown(stage, motion::ball_at(curves, m.time - 1.5)), "the blue ball");

	app.click_element(qbui::find_text(app.root_tree(), "Pause"));
	app.step();
	double paused = m.time;
	app.set_time(3 * time::SEC);
	app.step();
	test::eq(m.time, paused);

	// muting the red track hides its ball; an edit of the curves moves the blue one at once
	tl.edit.tracks[0].muted = true;
	m.timeline.notify(&app);
	curves.curves[0].keys[0].value = 100;
	m.editor.notify(&app);
	app.step();
	stage = find_size(app.root_tree(), motion::STAGE_W, motion::STAGE_H);
	test::eq(balls(stage), 1);
	test::@check(ball_shown(stage, motion::ball_at(curves, paused - 1.5)), "the blue ball, moved");
}

fn void the_inspector_keys_recolors_and_paints_the_backdrop_and_the_meter_hears_a_landing() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
	app.set_time((Duration)0);
	entity::Handle{Motion} h = entity::create(&app, motion::new_motion(&app));
	app.set_root(h);
	app.step(1360, 720);
	Motion* m = h.get(&app)!!;
	kit::CurveEdit* curves = &m.editor.get(&app)!!.edit;
	kit::TimelineEdit* clips = &m.timeline.get(&app)!!.edit;
	test::@check(qbui::find_text(app.root_tree(), "Red ball") != null, "the red layer is inspected");

	// at 0 s both curves have a key: the X row's button deletes it
	sz before = curves.curves[0].keys.len();
	Element* x = qbui::find_text(app.root_tree(), "X");
	Element* row = x.parent.parent;
	app.click_element(row.last_child);
	app.step();
	test::eq(curves.curves[0].keys.len(), before - 1);

	// a drag on the picker's square colors the red ball's clip
	Element* square = find_size(app.root_tree(), 130, 130);
	app.click(square.rect.x + 120, square.rect.y + 10);
	app.step();
	test::eq(clips.tracks[0].clips[0].color, m.picker.get(&app)!!.color());

	// a click on the backdrop's strip adds a stop to the stage's gradient
	Element* strip = find_size(app.root_tree(), 148, kit::GRADIENT_STRIP_H);
	app.click(strip.rect.x + 74, strip.rect.y + 10);
	app.step();
	Element* stage = find_size(app.root_tree(), motion::STAGE_W, motion::STAGE_H);
	test::eq(stage.style.bg_gradient.count, 3);

	// just after the first landing at 0.7 s the meter is loud
	app.click_element(qbui::find_text(app.root_tree(), "Play"));
	app.step();
	@run_to(&app, (Duration)0, 750 * time::MS);
	test::@check(m.meter.level > -20, "the meter hears the thud: %f dBFS", m.meter.level);
}
