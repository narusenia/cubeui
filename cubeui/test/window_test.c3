module cubeui::window_test @test;
import cubeui, cubeui::entity;

struct Empty {
	int unused;
}

// Without a platform, as in headless tests, an App runs nothing and has no open window.
fn void an_app_without_windows_returns_from_run_at_once() {
	App app;
	app.init(mem);
	defer app.free();
	entity::create{Empty}(&app, { });

	app.run();
	test::@check(!app.has_windows());
}

struct Swatch {
	int unused;
}

fn void Swatch.render(&self, Cx* cx) {
	cx.@div({ .bg = cubeui::rgb(0x102030) }) {
	};
}

fn void the_root_view_renders_offscreen() {
	App app;
	app.init(mem);
	defer app.free();
	entity::create{Swatch}(&app, { });
	@pool() {
		char[] rgba = app.render_offscreen(4, 2, 2, tmem)!!;
		test::eq(rgba.len, 8 * 4 * 4);
		test::@check(rgba[0] == 0x10 && rgba[1] == 0x20 && rgba[2] == 0x30 && rgba[3] == 0xff);
	};
}
