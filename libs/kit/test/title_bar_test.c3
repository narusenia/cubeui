module qbui::kit::title_bar_test;
import qbui, qbui::kit, qbui::entity;

struct Host {
	Titlebar frame;
	kit::TitleBarLookOf look_of;
	int minimizes, maximizes, closes;
}

fn void Host.minimize(&self, Cx* cx) => self.minimizes++;

fn void Host.maximize(&self, Cx* cx) => self.maximizes++;

fn void Host.close(&self, Cx* cx) => self.closes++;

fn void Host.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN, .grow = 1 }) {
		kit::title_bar(
			cx,
			{
				.title = "project",
				.detail = "main.c3",
				.frame = self.frame,
				.on_minimize = cx.on_click(&Host.minimize),
				.on_maximize = cx.on_click(&Host.maximize),
				.on_close = cx.on_click(&Host.close),
			},
			self.look_of
		);
	};
}

// An app's own look: the kit's, with a taller bar.
fn kit::TitleBarLook tall_bar(Theme* t) {
	kit::TitleBarLook look = kit::title_bar_look(t);
	look.bar.h = 40;
	return look;
}

macro void @step(App* app) {
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 600, 120, tmem, &app.fonts);
	};
}

fn Element* find_text(Element* e, String text) {
	if (e.text == text) return e;
	for (Element* c = e.first_child; c; c = c.next) {
		Element* found = find_text(c, text);
		if (found) return found;
	}
	return null;
}

fn void click(App* app, float x, float y) {
	app.pointer({ .kind = POINTER_DOWN, .x = x, .y = y, .button = qbui::LEFT_BUTTON, .clicks = 1 });
	app.pointer({ .kind = POINTER_UP, .x = x, .y = y, .button = qbui::LEFT_BUTTON });
	@step(app);
}

module qbui::kit::title_bar_test @test;
import qbui, qbui::kit, qbui::entity;

fn void a_title_bar_under_transparent_macos_buttons_leaves_them_room_and_drags() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
	entity::Handle{Host} host = entity::create(&app, (Host) { .frame = TRANSPARENT });
	app.set_root(host);
	@step(&app);

	test::@check(find_text(app.root_tree(), "project").rect.x >= kit::TRAFFIC_LIGHTS_WIDTH);
	test::@check(find_text(app.root_tree(), "main.c3") != null);
	test::eq(app.window_area(300, 16), WindowArea.DRAG);
	test::eq(app.window_area(590, 16), WindowArea.DRAG); // no buttons of its own
}

fn void a_frameless_title_bar_has_window_buttons_that_do_not_drag() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
	entity::Handle{Host} host = entity::create(&app, (Host) { .frame = NONE });
	app.set_root(host);
	@step(&app);

	test::eq(app.window_area(260, 16), WindowArea.DRAG);
	for (int i = 0; i < 3; i++) {
		float x = 600 - (i + 0.5f) * kit::WINDOW_BUTTON_WIDTH;
		test::eq(app.window_area(x, 16), WindowArea.NORMAL);
		click(&app, x, 16);
	}
	Host* h = host.get(&app)!!;
	test::@check(h.minimizes == 1 && h.maximizes == 1 && h.closes == 1);
}

fn void an_app_changes_the_height_of_the_title_bar_in_its_look() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
	entity::Handle{Host} host = entity::create(&app, (Host) { .frame = NONE, .look_of = &tall_bar });
	app.set_root(host);
	@step(&app);

	Element* bar = find_text(app.root_tree(), "project").parent.parent;
	test::eq(bar.rect.h, 40f);
	test::eq(app.window_area(300, 36), WindowArea.DRAG);
}
