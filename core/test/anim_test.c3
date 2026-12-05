module cubeui::anim_test_support;
import cubeui, cubeui::entity, std::time;

// Fades in over 100 ms when it gets `true`.
struct Fader {
	anim::Tween{float} fade;
	float shown;
}

fn void Fader.update(&self, Cx* cx, bool on) => self.fade.to(cx, on ? 1 : 0, 100 * time::MS, ease::LINEAR);

fn void Fader.render(&self, Cx* cx) {
	self.shown = cx.animate(&self.fade);
	cx.@div({ }) {
	};
}

// Moves `x` with cx.tween and `s` with cx.spring, toward 100 and 10 when `far`; `hidden` stops reading the tween.
struct Mover {
	bool far;
	bool hidden;
	float x;
	float s;
}

fn void Mover.update(&self, Cx* cx, bool far) => self.far = far;

fn void Mover.render(&self, Cx* cx) {
	if (!self.hidden) self.x = cx.tween(self.far ? 100f : 0f, cubeui::ms(100), ease::LINEAR);
	self.s = cx.spring(self.far ? 10f : 0f);
	cx.box();
}

// Two tweens from one line in a loop, without keys, toward different targets.
struct Pair {
	bool on;
	float[2] v;
}

fn void Pair.update(&self, Cx* cx, bool on) => self.on = on;

fn void Pair.render(&self, Cx* cx) {
	foreach (i, &v : self.v) *v = cx.tween(self.on ? 10f * (float)(i + 1) : 0f, cubeui::ms(100), ease::LINEAR);
	cx.box();
}

module cubeui::anim_test @test;
import cubeui, cubeui::entity, cubeui::anim_test_support, std::time, std::math;

macro void @near(float got, float want, float within = 1e-4) {
	test::@check(math::abs(got - want) < within, "got %f, want %f", got, want);
}

fn void a_tween_moves_along_its_curve() {
	App app;
	app.init(mem);
	defer app.free();
	anim::Tween{float} t;
	t.set(10);
	t.to(&app, 30, 200 * time::MS, ease::LINEAR);

	@near(t.at((Duration)0), 10);
	@near(t.at(50 * time::MS), 15);
	@near(t.at(200 * time::MS), 30);
	@near(t.at(time::SEC), 30);
	test::@check(t.running(199 * time::MS));
	test::@check(!t.running(200 * time::MS));
}

fn void a_new_target_starts_from_the_value_shown() {
	App app;
	app.init(mem);
	defer app.free();
	app.set_time((Duration)0);
	app.frame();
	anim::Tween{float} t;
	t.to(&app, 100, 100 * time::MS, ease::LINEAR);

	app.set_time(40 * time::MS);
	app.frame();
	t.to(&app, 0, 100 * time::MS, ease::LINEAR);
	@near(t.at(40 * time::MS), 40);
	@near(t.at(90 * time::MS), 20);
}

fn void colors_and_points_tween_by_component() {
	App app;
	app.init(mem);
	defer app.free();
	anim::Tween{Color} c;
	c.set({ 0, 0, 0, 255 });
	c.to(&app, (Color) { 200, 100, 50, 255 }, 100 * time::MS, ease::LINEAR);
	Color half = c.at(50 * time::MS);
	test::eq(half.r, 100);
	test::eq(half.g, 50);
	test::eq(half.b, 25);
	test::eq(half.a, 255);

	anim::Tween{float[<2>]} p;
	p.to(&app, (float[<2>]) { 4, 8 }, 100 * time::MS, ease::LINEAR);
	@near(p.at(25 * time::MS).x, 1);
	@near(p.at(25 * time::MS).y, 2);
}

fn void frames_are_wanted_only_while_an_animation_runs() {
	App app;
	app.init(mem);
	defer app.free();
	app.set_time((Duration)0);
	entity::Handle{Fader} h = entity::create(&app, (Fader) { });
	app.frame();
	test::@check(!app.needs_frame());

	h.send(&app, true);
	app.frame();
	@near(h.get(&app)!!.shown, 0);
	test::@check(app.needs_frame());
	app.set_time(50 * time::MS);
	app.frame();
	@near(h.get(&app)!!.shown, 0.5);
	test::@check(app.needs_frame());
	app.set_time(100 * time::MS);
	app.frame();
	@near(h.get(&app)!!.shown, 1);
	test::@check(!app.needs_frame(), "the animation ended, so no more frames");
}

fn void a_spring_follows_the_damped_oscillator() {
	App app;
	app.init(mem);
	defer app.free();
	anim::Spring{float} s;
	s.set(0);
	s.to(&app, 1);

	// x(t) = 1 - e^(-zw t) (cos(wd t) + zw / wd sin(wd t)), with stiffness 170, damping 26 and mass 1
	double w = math::sqrt(170.0);
	double zw = 13.0;
	double wd = math::sqrt(w * w - zw * zw);
	foreach (ms : (int[]) { 50, 100, 200, 400 }) {
		double t = ms / 1000.0;
		double want = 1 - math::exp(-zw * t) * (math::cos(wd * t) + zw / wd * math::sin(wd * t));
		@near(s.at(ms * time::MS), (float)want, 0.01);
	}
	test::@check(s.running(400 * time::MS));
	@near(s.at(3 * time::SEC), 1, 1e-6);
	test::@check(!s.running(3 * time::SEC));
}

fn void a_spring_keeps_its_speed_when_the_target_changes() {
	App app;
	app.init(mem);
	defer app.free();
	app.set_time((Duration)0);
	app.frame();
	anim::Spring{float} s;
	s.to(&app, 100);
	float before = s.at(100 * time::MS);

	app.set_time(100 * time::MS);
	app.frame();
	s.to(&app, 0);
	test::@check(s.at(110 * time::MS) > before, "still moving up for a moment");
}

fn void a_timeline_plays_parts_in_sequence_and_together_and_repeats_backward() {
	Timeline tl = { .repeat = 1, .alternate = true };
	uint a = tl.then(100 * time::MS);
	tl.wait(50 * time::MS);
	uint b = tl.then(100 * time::MS);
	uint c = tl.with(200 * time::MS);
	test::eq((long)tl.length, (long)(350 * time::MS));

	App app;
	app.init(mem);
	defer app.free();
	app.set_time((Duration)0);
	app.frame();
	test::eq(tl.at(a, (Duration)0), 0);
	tl.play(&app);

	@near(tl.at(a, 50 * time::MS), 0.5);
	@near(tl.at(b, 50 * time::MS), 0);
	@near(tl.at(a, 200 * time::MS), 1);
	@near(tl.at(b, 200 * time::MS), 0.5);
	@near(tl.at(c, 200 * time::MS), 0.25);
	// the second pass runs backward: 400 ms is 300 ms into the first pass
	@near(tl.at(b, 400 * time::MS), 1);
	@near(tl.at(c, 400 * time::MS), 0.75);
	test::@check(tl.running(600 * time::MS));
	test::@check(!tl.running(700 * time::MS));
	@near(tl.at(a, 800 * time::MS), 0); // ended where the backward pass ends
}

fn void tween_and_spring_calls_move_toward_a_changed_target() {
	App app;
	app.init(mem);
	defer app.free();
	app.set_time((Duration)0);
	entity::Handle{Mover} h = entity::create(&app, (Mover) { });
	app.frame();
	@near(h.get(&app)!!.x, 0); // first seen: at the target, at rest
	test::@check(!app.needs_frame());

	h.send(&app, true);
	app.frame();
	app.set_time(cubeui::ms(50));
	app.frame();
	@near(h.get(&app)!!.x, 50);
	float halfway = h.get(&app)!!.s;
	test::@check(halfway > 0 && halfway < 10, "the spring is on its way: %f", halfway);
	app.set_time(cubeui::ms(2000));
	while (app.needs_frame()) app.frame();
	@near(h.get(&app)!!.x, 100);
	@near(h.get(&app)!!.s, 10);
	test::eq(app.animated.len(), 2);

	h.get(&app)!!.hidden = true;
	app.entities.slots[h.index].dirty = true;
	app.frame();
	test::eq(app.animated.len(), 1); // a render that did not read the tween dropped it
	h.release(&app)!!;
	app.frame();
	test::eq(app.animated.len(), 0);
}

fn void tweens_sharing_a_line_move_apart_and_settle() {
	App app;
	app.init(mem);
	defer app.free();
	app.set_time((Duration)0);
	entity::Handle{Pair} h = entity::create(&app, (Pair) { });
	app.frame();
	h.send(&app, true);
	app.frame();
	app.set_time(cubeui::ms(50));
	app.frame();
	@near(h.get(&app)!!.v[0], 5);
	@near(h.get(&app)!!.v[1], 10);
	app.set_time(cubeui::ms(100));
	app.frame();
	test::@check(!app.needs_frame(), "both settled, so no more frames");
	@near(h.get(&app)!!.v[1], 20);
}
