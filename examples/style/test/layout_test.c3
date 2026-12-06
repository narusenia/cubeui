module gallery::layout_test @test;
import gallery, cubeui, std::io, std::io::file, std::os::env;

// The layout of the gallery at 720 x 1200, against test/layout.txt; CUBEUI_UPDATE_REFERENCE=1 rewrites it.
// Text is measured by CoreText on macOS and by HarfBuzz elsewhere, so Linux keeps its own snapshot.
const String SNAPSHOT = env::DARWIN ? "test/layout.txt" : "test/layout.linux.txt";

fn void layout_matches_the_snapshot() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../assets/fonts/NotoSansJP.ttf")!!;
	entity::create{Gallery}(&app, { });
	app.frame();

	@pool() {
		cubeui::layout(app.root_tree(), 720, 1200, tmem, &app.fonts);
		String actual = cubeui::dump(app.root_tree(), tmem);
		if (env::tget_var("CUBEUI_UPDATE_REFERENCE") ?? "" == "1" || !file::exists(SNAPSHOT)) {
			file::save(SNAPSHOT, actual)!!;
		}
		String expected = (String)file::load_temp(SNAPSHOT)!!;
		if (actual != expected) io::printn(actual);
		test::eq(actual, expected);
	};
}
