module dashboard::test_helpers;
import dashboard;

// A year's sales, of one region or of all (-1).
fn double year_total(int year, int region = -1) {
	double total;
	for (sz r = 0; r < dashboard::regions.len; r++) {
		if (region >= 0 && region != r) continue;
		for (sz m = 0; m < 12; m++) total += dashboard::sale(year, r, m);
	}
	return total;
}

module dashboard::dashboard_test @test;
import dashboard, dashboard::test_helpers, qbui, qbui::kit, std::io, std::io::file, std::os::env, std::math, std::thread, std::time;

// Text is rasterized by CoreText on macOS, FreeType on Linux and DirectWrite on Windows, so each keeps its own image.
const String REFERENCE = env::DARWIN ? "test/dashboard.ppm"
	: env::WIN32 ? "test/dashboard.windows.ppm"
	: "test/dashboard.linux.ppm";
const int TOLERANCE = 2; // per channel, for differences between GPUs
const float WIDTH = 960;
const float HEIGHT = 760;

macro Handle{Dashboard} @open(App* app) {
	app.init(mem);
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
	dashboard::load_time = (Duration)0;
	Handle{Dashboard} h = qbui::create{Dashboard}(app, dashboard::new_dashboard(app));
	app.set_root(h);
	return h;
}

// Frames until the load's coroutine has finished and nothing is left to draw.
macro void settle(App* app) {
	for (int i = 0; i < 200 && app.needs_frame() || i < 3; i++) {
		app.step(WIDTH, HEIGHT);
		thread::sleep(2 * time::MS);
	}
}

fn void the_year_loads_then_the_charts_show_it() {
	App app;
	defer app.free();
	Handle{Dashboard} h = @open(&app);
	dashboard::load_time = 50 * time::MS;
	app.step(WIDTH, HEIGHT);
	Dashboard* d = h.get(&app);
	test::@check(!d.loaded);
	test::@check(d.month_data.peek(&app).len == 0, "nothing to draw while loading");

	settle(&app);
	test::@check(d.loaded);
	test::eq(d.total, test_helpers::year_total(2026));
	test::eq(
		d.month_data.peek(&app)[0].values[0],
		dashboard::sale(2026, 0, 0) + dashboard::sale(2026, 1, 0) + dashboard::sale(2026, 2, 0)
	);
	test::eq(d.quarter_data.peek(&app).len, 3);
	test::@check(qbui::find_text(app.root_tree(), kit::chart_number(test_helpers::year_total(2026))) != null);
}

fn void a_region_filters_the_loaded_year_without_loading_it_again() {
	App app;
	defer app.free();
	Handle{Dashboard} h = @open(&app);
	settle(&app);
	Dashboard* d = h.get(&app);
	dashboard::load_time = 10 * time::SEC; // a load now would leave the old numbers in this frame
	app.click_element(qbui::find_text(app.root_tree(), "South"));
	test::eq(d.region.peek(&app), 2);
	test::eq(d.total, test_helpers::year_total(2026, 1));
	test::eq(d.quarter_data.peek(&app).len, 1);
	test::eq(d.quarter_data.peek(&app)[0].name, "South");
	test::eq(d.share_values[0], test_helpers::year_total(2026, 0)); // the share keeps every region
}

fn void another_year_loads_and_keeps_the_region() {
	App app;
	defer app.free();
	Handle{Dashboard} h = @open(&app);
	settle(&app);
	Dashboard* d = h.get(&app);
	d.region.set(&app, 1);
	settle(&app);
	app.click_element(qbui::find_text(app.root_tree(), "2024"));
	settle(&app);
	test::eq(d.year.peek(&app), 0);
	test::eq(d.total, test_helpers::year_total(2024, 0));
}

fn void the_dashboard_matches_the_reference_image() {
	App app;
	defer app.free();
	@open(&app);
	settle(&app);

	@pool() {
		char[] rgba = app.render_offscreen((uint)WIDTH, (uint)HEIGHT, 1, tmem)!!;
		DString ppm;
		ppm.tinit();
		ppm.appendf("P6\n%d %d\n255\n", (int)WIDTH, (int)HEIGHT);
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
