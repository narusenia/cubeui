module qbui::kit::menu_bar_test @test;
import qbui, qbui::kit, qbui::entity, std::time;

struct Window {
	entity::Handle{kit::MenuBar} bar;
	int saved;
}

fn void Window.save(&self, Cx* cx) => self.saved++;

fn void Window.render(&self, Cx* cx) {
	MenuItem[] file = { { .label = "Save", .keys = "primary+s", .on = cx.on_click(&Window.save) } };
	cx.set_menu_bar({ { .label = "File", .items = file } });
	cx.@div({ .flex = COLUMN, .align = START }) {
		cx.view(self.bar);
	};
}

macro void @step(App* app) {
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 400, 300, tmem, &app.fonts);
	};
}

macro void click(App* app, float x, float y) {
	app.pointer({ .kind = POINTER_DOWN, .x = x, .y = y, .button = qbui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_UP, .x = x, .y = y, .button = qbui::LEFT_BUTTON });
	@step(app);
}

// Without native menus the bar draws "File"; a click opens it and a click on "Save" sends its message.
fn void the_kit_draws_the_menu_bar_where_the_os_has_none() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../assets/fonts/NotoSansJP.ttf")!!;
	entity::Handle{kit::MenuBar} bar = entity::create(&app, kit::menu_bar());
	entity::Handle{Window} h = entity::create(&app, (Window) { .bar = bar });
	app.set_root(h);
	@step(&app);
	@step(&app); // the bar renders again once the menus are set

	Element* file = app.root_tree().first_child.first_child;
	test::eq(file.first_child.text, "File");
	click(&app, file.rect.x + 5, file.rect.y + 5);
	test::eq(app.menus.open, 0);

	Element* popup = file.first_child.next;
	test::ne(popup.popup, null);
	Element* save = popup.first_child.first_child;
	click(&app, save.rect.x + 5, save.rect.y + 5);
	test::eq(h.get(&app)!!.saved, 1);
	test::eq(app.menus.open, -1);
}
