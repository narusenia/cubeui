module qbui::kit::menu_bar_test @test;
import qbui, qbui::kit, qbui::entity, std::time;

struct Window {
	entity::Handle{kit::MenuBar} bar;
	int saved;
	int opened;
}

fn void Window.save(&self, Cx* cx) => self.saved++;

fn void Window.open_recent(&self, Cx* cx) => self.opened++;

fn void Window.render(&self, Cx* cx) {
	MenuItem[] recent = { { .label = "a.txt", .on = cx.on_click(&Window.open_recent) } };
	MenuItem[] file = {
		{ .label = "Save", .keys = "primary+s", .on = cx.on_click(&Window.save) },
		{ .label = "Recent", .items = recent },
		{ .label = "Close", .disabled = true, .on = cx.on_click(&Window.save) },
	};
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

fn void a_submenu_opens_beside_its_item_and_its_items_send_their_messages() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../assets/fonts/NotoSansJP.ttf")!!;
	entity::Handle{kit::MenuBar} bar = entity::create(&app, kit::menu_bar());
	entity::Handle{Window} h = entity::create(&app, (Window) { .bar = bar });
	app.set_root(h);
	@step(&app);
	@step(&app);

	Element* file = app.root_tree().first_child.first_child;
	click(&app, file.rect.x + 5, file.rect.y + 5);
	file = app.root_tree().first_child.first_child;
	Element* recent = file.first_child.next.first_child.first_child.next;
	test::eq(recent.first_child.text, "Recent ›");
	click(&app, recent.rect.x + 5, recent.rect.y + 5);
	file = app.root_tree().first_child.first_child; // the bar rendered again
	recent = file.first_child.next.first_child.first_child.next;
	Element* sub = recent.first_child;
	while (sub && !sub.popup) sub = sub.next;
	test::@check(sub != null, "the submenu is open");
	test::@check(sub.rect.x >= recent.rect.x + recent.rect.w, "beside its item");
	Element* item = sub.first_child.first_child;
	click(&app, item.rect.x + 5, item.rect.y + 5);
	test::eq(h.get(&app)!!.opened, 1);
	test::eq(app.menus.open, -1);
}

fn void a_press_on_a_disabled_item_leaves_the_menu_open() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../assets/fonts/NotoSansJP.ttf")!!;
	entity::Handle{kit::MenuBar} bar = entity::create(&app, kit::menu_bar());
	entity::Handle{Window} h = entity::create(&app, (Window) { .bar = bar });
	app.set_root(h);
	@step(&app);
	@step(&app);

	Element* file = app.root_tree().first_child.first_child;
	click(&app, file.rect.x + 5, file.rect.y + 5);
	file = app.root_tree().first_child.first_child;
	Element* close = file.first_child.next.first_child.first_child.next.next;
	test::eq(close.first_child.text, "Close");
	click(&app, close.rect.x + 5, close.rect.y + 5);
	test::eq(app.menus.open, 0);
	test::eq(h.get(&app)!!.saved, 0);
}
