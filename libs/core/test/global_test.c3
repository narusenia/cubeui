module qbui::global_test @test;
import qbui;

struct Settings {
	bool dark;
}

fn void Settings.update(&self, Cx* cx, bool dark) {
	self.dark = dark;
	cx.notify();
}

// A view two levels down that reads the global without being handed anything.
struct Leaf {
	bool dark;
	int renders;
}

fn void Leaf.render(&self, Cx* cx) {
	self.renders++;
	self.dark = cx.global(Settings)!!.dark;
	cx.@div({ }) {
	};
}

struct Middle {
	Handle{Leaf} leaf;
}

fn void Middle.render(&self, Cx* cx) {
	cx.@div({ }) {
		cx.view(self.leaf);
	};
}

struct Top {
	Handle{Middle} middle;
}

fn void Top.render(&self, Cx* cx) {
	cx.@div({ }) {
		cx.view(self.middle);
	};
}

fn void a_deep_view_reads_a_global_and_follows_its_changes() {
	App app;
	app.init(mem);
	defer app.free();
	qbui::set_global(&app, (Settings) { });
	Handle{Leaf} leaf = qbui::create(&app, (Leaf) { });
	Handle{Middle} middle = qbui::create(&app, (Middle) { leaf });
	qbui::create{Top}(&app, { middle });
	app.frame();
	test::@check(!leaf.get(&app).dark);

	qbui::global_handle(&app, Settings)!!.send(&app, true);
	app.frame();
	test::@check(leaf.get(&app).dark);
	test::eq(leaf.get(&app).renders, 2);

	qbui::set_global(&app, (Settings) { false });
	app.frame();
	test::@check(!leaf.get(&app).dark);
}

fn void a_global_never_set_is_missing() {
	App app;
	app.init(mem);
	defer app.free();
	Cx cx = { .app = &app };
	test::eq(@catch(cx.global(Settings)), qbui::NO_GLOBAL);
	test::eq(@catch(qbui::global_handle(&app, Settings)), qbui::NO_GLOBAL);
}

fn void a_released_global_is_missing_and_can_be_set_again() {
	App app;
	app.init(mem);
	defer app.free();
	Cx cx = { .app = &app };
	qbui::set_global(&app, (Settings) { }).release(&app)!!;

	test::eq(@catch(cx.global(Settings)), qbui::NO_GLOBAL);
	qbui::set_global(&app, (Settings) { true });
	test::@check(cx.global(Settings)!!.dark);
}
