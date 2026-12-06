module chart::render_test @test;
import chart, cubeui, std::io, std::io::file, std::os::env, std::math;

// The chart drawn offscreen at 360 x 220, twice as dense, against test/chart.ppm (binary PPM);
// CUBEUI_UPDATE_REFERENCE=1 rewrites it.
// Text is rasterized by CoreText on macOS, FreeType on Linux and HarfBuzz on Windows, so each keeps its own image.
const String REFERENCE = env::DARWIN ? "test/chart.ppm"
	: env::WIN32 ? "test/chart.windows.ppm"
	: "test/chart.linux.ppm";
const int TOLERANCE = 2; // per channel, for differences between GPUs

fn void the_chart_matches_the_reference_image() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../assets/fonts/NotoSansJP.ttf")!!;
	entity::create{Chart}(
		&app,
		{ .title = "Visitors per month", .values = { 42, 48, 61, 58, 72, 90, 104, 98, 83, 70, 55, 63 } }
	);

	@pool() {
		char[] rgba = app.render_offscreen(360, 220, 2, tmem)!!;
		DString ppm;
		ppm.tinit();
		ppm.appendf("P6\n%d %d\n255\n", 720, 440);
		for (sz i = 0; i < rgba.len; i += 4) ppm.append(rgba[i:3]);
		char[] actual = ppm.str_view();

		if (env::tget_var("CUBEUI_UPDATE_REFERENCE") ?? "" == "1" || !file::exists(REFERENCE)) {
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
