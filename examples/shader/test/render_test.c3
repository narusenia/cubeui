module shader::render_test @test;
import shader, shader::shaders, qbui, std::time, std::io, std::io::file, std::os::env, std::math;

// The panel drawn offscreen at 240 x 220, twice as dense, 1.5 s into the App's time, against test/shader.ppm (binary PPM);
// QBUI_UPDATE_REFERENCE=1 rewrites it.
// Text is rasterized by CoreText on macOS, FreeType on Linux and HarfBuzz on Windows, so each keeps its own image.
const String REFERENCE = env::DARWIN ? "test/shader.ppm"
	: env::WIN32 ? "test/shader.windows.ppm"
	: "test/shader.linux.ppm";
const int TOLERANCE = 2; // per channel, for differences between GPUs

fn void the_gradient_at_a_fixed_time_matches_the_reference_image() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../assets/fonts/NotoSansJP.ttf")!!;
	app.set_time(1500 * time::MS);
	entity::create{Waves}(&app, { app.shader(shaders::GRADIENT), app.shader(shaders::FROST), 0 });

	@pool() {
		char[] rgba = app.render_offscreen(240, 220, 2, tmem)!!;
		DString ppm;
		ppm.tinit();
		ppm.appendf("P6\n%d %d\n255\n", 480, 440);
		for (sz i = 0; i < rgba.len; i += 4) ppm.append(rgba[i:3]);
		char[] actual = ppm.str_view();

		if (env::tget_var("QBUI_UPDATE_REFERENCE") ?? "" == "1" || !file::exists(REFERENCE)) {
			file::save(REFERENCE, actual)!!;
		}
		char[] expected = file::load_temp(REFERENCE)!!;
		test::eq(expected.len, actual.len);
		int worst = 0;
		foreach (i, b : expected) worst = math::max(worst, math::abs((int)b - (int)actual[i]));
		if (worst > TOLERANCE) file::save(REFERENCE.tconcat(".actual.ppm"), actual)!!;
		test::@check(worst <= TOLERANCE, "differs by %d; see %s.actual.ppm", worst, REFERENCE);
	};
}
