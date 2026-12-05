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
