module qbui::menu_test @test;
import qbui, qbui::entity;

struct Doc {
	int saved;
	int copied;
	bool can_save;
}

fn void Doc.save(&self, Cx* cx) => self.saved++;

fn void Doc.copy(&self, Cx* cx) => self.copied++;

fn void Doc.render(&self, Cx* cx) {
	MenuItem[] file = {
		{
			.label = "Save",
			.keys = "primary+s",
			.on = cx.on_click(&Doc.save),
			.disabled = !self.can_save,
			.checked = self.can_save
		},
		{ }, // a separator
	};
	cx.set_menu_bar({ { .label = "File", .items = file } });
	cx.box({ .w = 10, .h = 10 }, cx.on_right_click(&Doc.open_context));
}

fn void Doc.open_context(&self, Cx* cx) {
	cx.show_menu({ { .label = "Copy", .on = cx.on_click(&Doc.copy) } }); // at the pointer
}

macro void press_save(App* app) {
	Modifiers mods = { .cmd = env::DARWIN, .ctrl = !env::DARWIN };
	app.key({ .kind = KEY_DOWN, .key = (Key)'s', .mods = mods });
	app.key({ .kind = KEY_UP, .key = (Key)'s', .mods = mods });
	app.frame();
}

fn void a_menu_item_runs_from_its_chord_unless_disabled() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Doc} h = entity::create(&app, { .can_save = false });
	app.frame();
	Doc* doc = h.get(&app)!!;

	test::eq(app.menus.bar.len, 1);
	test::eq(app.menus.bar[0].items.len, 2);
	press_save(&app);
	test::eq(doc.saved, 0);

	test::@check(!app.menus.bar[0].items[0].checked);
	doc.can_save = true;
	(void)h.notify(&app);
	app.frame();
	test::@check(app.menus.bar[0].items[0].checked, "the copy keeps the check mark, and changing it copies again");
	press_save(&app);
	test::eq(doc.saved, 1);
}

fn void the_same_menus_set_again_keep_their_copy() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Doc} h = entity::create(&app, { .can_save = true });
	app.frame();
	MenuItem* before = app.menus.bar.ptr;

	(void)h.notify(&app);
	app.frame();
	test::eq(app.menus.bar.ptr, before);
	ulong id = app.menus.id_of(&app.menus.bar[0].items[0]);
	test::eq(id, (ulong)1);
	app.choose_menu(id); // as a MENU event does
	app.frame();
	test::eq(h.get(&app)!!.saved, 1);
}

fn void a_context_menu_without_native_menus_is_left_to_the_kit() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Doc} h = entity::create(&app, { });
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 100, 100, tmem);
	};
	app.pointer({ .kind = POINTER_DOWN, .x = 6, .y = 7, .button = qbui::RIGHT_BUTTON });
	app.pointer({ .kind = POINTER_UP, .x = 6, .y = 7, .button = qbui::RIGHT_BUTTON });
	app.frame();

	test::eq(app.menus.context_open, true);
	test::@check(app.menus.context_x == 6 && app.menus.context_y == 7, "opens where the pointer is");
	app.choose_menu(app.menus.id_of(&app.menus.context[0]));
	app.frame();
	test::eq(h.get(&app)!!.copied, 1);
	test::eq(app.menus.context_open, false);
}

fn void the_kit_can_draw_context_menus_where_the_os_has_them() {
	foreach (drawn : (bool[]) { false, true }) {
		App app;
		app.init(mem);
		defer app.free();
		entity::Handle{Doc} h = entity::create(&app, { });
		stub::Stub stub = { .native_menus = true };
		app.set_platform(&stub);
		app.add_window(&stub, h.index, h.generation);
		app.draw_context_menus(drawn);
		app.frame();
		@pool() {
			qbui::layout(app.root_tree(), 100, 100, tmem);
		};
		app.pointer({ .kind = POINTER_DOWN, .x = 5, .y = 5, .button = qbui::RIGHT_BUTTON });
		app.pointer({ .kind = POINTER_UP, .x = 5, .y = 5, .button = qbui::RIGHT_BUTTON });
		app.frame();
		test::eq(stub.menus_shown, drawn ? 0 : 1);
		test::eq(app.menus.context_open, drawn);
	}
}
