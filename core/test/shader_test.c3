module qbui::shader_test @test;
import qbui, qbui::entity, std::collections::list, std::time;

const ShaderSource FLAT = { .vertex = "vertex", .fragment = "fragment" };

struct Panel {
	Shader flat;
	Shader moving;
}

fn void Panel.render(&self, Cx* cx) {
	cx.@div({ .align = START }) {
		cx.shader(self.flat, { .w = 40, .h = 20, .rounded = 4 }, a: { 1, 0, 0, 1 }, b: { 0, 0, 1, 1 });
		cx.shader(self.moving, { .w = 10, .h = 10 }, animated: true);
	};
}

fn void shader_elements_become_custom_quads_with_time_and_parameters() {
	App app;
	app.init(mem);
	defer app.free();
	Shader flat = app.shader(FLAT);
	Shader moving = app.shader(FLAT);
	test::eq(moving.id, (uint)2);
	app.set_time(1500 * time::MS);
	entity::create{Panel}(&app, { flat, moving });
	app.frame();

	@pool() {
		qbui::layout(app.root_tree(), 200, 100, tmem);
		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(app.root_tree(), &quads);
		test::eq(quads.len(), 2);
		test::eq(quads[0].params, (float[4]) { 4, 0, 0, 5 });
		test::eq(quads[1].params[1], 1); // the second shader
		test::eq(quads[0].uv[0], 1.5); // seconds
		test::eq(quads[0].background, (float[4]) { 1, 0, 0, 1 });
		test::eq(quads[0].border_color, (float[4]) { 0, 0, 1, 1 });
	};
}

fn void an_animated_shader_keeps_frames_coming() {
	App app;
	app.init(mem);
	defer app.free();
	entity::create{Panel}(&app, { app.shader(FLAT), app.shader(FLAT) });
	app.frame();
	test::@check(app.needs_frame());
}

fn void runs_split_where_the_shader_changes() {
	Quad[4] quads;
	quads[1].params = { 0, 0, 0, 5 };
	quads[2].params = { 0, 1, 0, 5 };
	test::eq(qbui::shader_run_end(&quads, 0), 1);
	test::eq(qbui::shader_run_end(&quads, 1), 2);
	test::eq(qbui::shader_run_end(&quads, 2), 3);
	test::eq(qbui::shader_run_end(&quads, 3), 4);
	test::eq(qbui::quad_shader(&quads[2]), 1);
}

struct Faded {
	Shader shader;
}

fn void Faded.render(&self, Cx* cx) {
	cx.@div({ .fade = 0.5, .align = START }) {
		cx.shader(self.shader, { .w = 10, .h = 10 }, a: { 1, 1, 1, 0.8 });
		cx.shader((Shader) { }, { .w = 10, .h = 10 });
	};
}

fn void fading_dims_a_shader_but_keeps_its_parameters_and_unmade_shaders_draw_nothing() {
	App app;
	app.init(mem);
	defer app.free();
	entity::create{Faded}(&app, { app.shader(FLAT) });
	app.frame();

	@pool() {
		qbui::layout(app.root_tree(), 100, 100, tmem);
		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(app.root_tree(), &quads);
		test::eq(quads.len(), 1);
		test::eq(quads[0].background[3], 0.8f);
		test::eq(quads[0].uv[1], 0.5f);
	};
}

// An effect around two boxes, one with its own effect inside, next to a plain box.
struct Effected {
	Shader effect;
}

fn void Effected.render(&self, Cx* cx) {
	cx.@div({ .align = START }) {
		cx.@shader(self.effect, { .w = 60, .h = 20, .fade = 0.5 }, a: { 1, 1, 1, 1 }) {
			cx.box({ .w = 10, .h = 10, .bg = qbui::rgb(0xff0000) });
			cx.@shader(self.effect, { .w = 20, .h = 10 }) {
				cx.box({ .w = 10, .h = 10, .bg = qbui::rgb(0x00ff00) });
			};
		};
		cx.box({ .w = 10, .h = 10, .bg = qbui::rgb(0x0000ff) });
	};
}

fn void an_effect_wraps_its_content_between_a_marker_and_its_quad() {
	App app;
	app.init(mem);
	defer app.free();
	entity::create{Effected}(&app, { app.shader(FLAT) });
	app.frame();

	@pool() {
		qbui::layout(app.root_tree(), 200, 100, tmem);
		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(app.root_tree(), &quads);
		Quad[] q = quads.array_view();
		test::eq(q.len, 5);
		test::@check(qbui::is_layer_start(&q[0]) && q[0].bounds == (float[4]) { 0, 0, 60, 20 });
		test::eq(q[1].background[0], 1); // the red box, not faded: the effect fades the content once
		test::eq(q[1].background[3], 1);
		test::eq(q[2].background[1], 1); // the green box, drawn plainly: effects do not nest
		test::@check(qbui::is_layer_end(&q[3]) && qbui::layer_end(q, 0) == 3);
		test::eq(q[3].uv[1], 0.5); // the effect's opacity
		test::eq(q[4].background[2], 1); // the blue box, after the effect
		test::eq(qbui::shader_run_end(q, 1, 2), 2); // runs stop at the limit a layer's content gives
	};
}
