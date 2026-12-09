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
	MenuItem[] recent = { { .label = "a.txt", .on = cx.handler(&Window.open_recent) } };
	MenuItem[] file = {
		{ .label = "Save", .keys = "primary+s", .on = cx.handler(&Window.save) },
		{ .label = "Recent", .items = recent },
		{ .label = "Close", .disabled = true, .on = cx.handler(&Window.save) },
	};
	cx.set_menu_bar({ { .label = "File", .items = file } });
	cx.@div({ .flex = COLUMN, .align = START }) {
		cx.view(self.bar);
	};
}

macro void @step(App* app) {
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 400, 300, &app.fonts);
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
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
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
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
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

fn void the_arrow_keys_move_through_the_menu_into_a_submenu_and_enter_chooses() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
	entity::Handle{kit::MenuBar} bar = entity::create(&app, kit::menu_bar());
	entity::Handle{Window} h = entity::create(&app, (Window) { .bar = bar });
	app.set_root(h);
	@step(&app);
	@step(&app);

	Element* file = app.root_tree().first_child.first_child;
	click(&app, file.rect.x + 5, file.rect.y + 5);
	kit::MenuBar* b = bar.get(&app)!!;
	app.press("down");
	@step(&app);
	test::eq(b.highlight[0], 1); // Save
	app.press("down");
	app.press("down"); // Close is disabled: back round to Save
	@step(&app);
	test::eq(b.highlight[0], 1);
	app.press("down");
	app.press("right"); // into Recent's submenu, on its first item
	@step(&app);
	test::eq(b.open_sub[0], 2);
	test::eq(b.highlight[1], 1);
	app.press("left");
	@step(&app);
	test::eq(b.open_sub[0], 0);
	app.press("right");
	app.press("enter");
	@step(&app);
	test::eq(h.get(&app)!!.opened, 1);
	test::eq(app.menus.open, -1);
}

fn void a_press_on_a_disabled_item_leaves_the_menu_open() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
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

module qbui::kit::menu_bar_test;
import qbui, qbui::kit, qbui::entity;

struct Page {
	entity::Handle{kit::MenuBar} bar;
	float inset; // the bar is this far from the window's top-left corner, as under a title bar of the app's own
}

fn void Page.context(
	&self,
	Cx* cx
) => cx.show_menu({ { .label = "Cut", .icon = qbui::icon(Lucide.SCISSORS) }, { .label = "Copy" } });

fn void Page.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN, .grow = 1, .pt = self.inset, .pl = self.inset }) {
		cx.view(self.bar);
		cx.box({ .grow = 1, .p = 20 }, cx.on_right_click(&Page.context));
	};
}

fn int count_icons(Element* e) {
	int n = e.icon ? 1 : 0;
	for (Element* c = e.first_child; c; c = c.next) n += count_icons(c);
	return n;
}

fn Element* find_popup(Element* e) {
	for (Element* c = e.first_child; c; c = c.next) {
		if (c.popup) return c;
		if (Element* p = find_popup(c)) return p;
	}
	return null;
}

module qbui::kit::menu_bar_test @test;
import qbui, qbui::kit, qbui::entity;

fn void a_context_menu_drawn_by_the_kit_opens_at_the_pointer() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
	entity::Handle{kit::MenuBar} bar = entity::create(&app, kit::menu_bar());
	entity::Handle{Page} h = entity::create(&app, (Page) { .bar = bar });
	app.set_root(h);
	@step(&app);

	app.pointer({ .kind = POINTER_DOWN, .x = 150, .y = 200, .button = qbui::RIGHT_BUTTON });
	app.pointer({ .kind = POINTER_UP, .x = 150, .y = 200, .button = qbui::RIGHT_BUTTON });
	@step(&app);
	@step(&app);

	Element* popup = find_popup(app.root_tree());
	test::@check(popup != null, "the menu is open");
	test::@check(popup.rect.x == 150 && popup.rect.y > 200 && popup.rect.y < 210, "under the pointer");
	test::eq(count_icons(popup), 1); // Cut's; Copy gets room to line up with it
}

fn void a_context_menu_opens_at_the_pointer_wherever_the_bar_sits() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
	entity::Handle{kit::MenuBar} bar = entity::create(&app, kit::menu_bar());
	entity::Handle{Page} h = entity::create(&app, (Page) { .bar = bar, .inset = 40 });
	app.set_root(h);
	@step(&app);

	app.pointer({ .kind = POINTER_DOWN, .x = 150, .y = 200, .button = qbui::RIGHT_BUTTON });
	app.pointer({ .kind = POINTER_UP, .x = 150, .y = 200, .button = qbui::RIGHT_BUTTON });
	@step(&app);
	@step(&app);

	Element* popup = find_popup(app.root_tree());
	test::@check(
		popup.rect.x == 150 && popup.rect.y > 200 && popup.rect.y < 210,
		"at %f, %f",
		popup.rect.x,
		popup.rect.y
	);
}

fn void an_app_changes_the_item_padding_and_the_keys_of_the_menus_in_their_look() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
	kit::MenuBar value = kit::menu_bar();
	value.look_of = &tight_items;
	entity::Handle{kit::MenuBar} bar = entity::create(&app, value);
	entity::Handle{Window} h = entity::create(&app, (Window) { .bar = bar });
	app.set_root(h);
	@step(&app);
	@step(&app);

	Element* file = app.root_tree().first_child.first_child;
	click(&app, file.rect.x + 5, file.rect.y + 5);
	Element* save = file.first_child.next.first_child.first_child;
	Element* label = save.first_child;
	test::eq(label.text, "Save");
	test::eq(save.rect.h, label.rect.h + 4);
	@pool() {
		test::eq(label.next.text, kit::format_chord("primary+s", tmem));
	};
}

module qbui::kit::menu_bar_test;
import qbui, qbui::kit;

// An app's own look: the kit's, with less padding in the items and the keys as symbols.
fn kit::MenuBarLook tight_items(Theme* t) {
	kit::MenuBarLook look = kit::menu_bar_look(t);
	look.item.py = 2;
	look.format_keys = true;
	return look;
}
