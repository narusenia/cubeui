module cubeui::shader_test @test;
import cubeui, cubeui::entity, std::collections::list, std::time;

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
		cubeui::layout(app.root_tree(), 200, 100, tmem);
		List{Quad} quads;
		quads.tinit();
		cubeui::draw_list(app.root_tree(), &quads);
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
	test::eq(cubeui::shader_run_end(&quads, 0), 1);
	test::eq(cubeui::shader_run_end(&quads, 1), 2);
	test::eq(cubeui::shader_run_end(&quads, 2), 3);
	test::eq(cubeui::shader_run_end(&quads, 3), 4);
	test::eq(cubeui::quad_shader(&quads[2]), 1);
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
		cubeui::layout(app.root_tree(), 100, 100, tmem);
		List{Quad} quads;
		quads.tinit();
		cubeui::draw_list(app.root_tree(), &quads);
		test::eq(quads.len(), 1);
		test::eq(quads[0].background[3], 0.8f);
		test::eq(quads[0].uv[1], 0.5f);
	};
}
