module qbui::theme_test @test;
import qbui, qbui::entity, qbui::stub, std::time;

struct Card {
	int unused;
}

fn void Card.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	cx.@div({ .bg = t.background, .p = t.space * 2 }) {
		cx.@div({ .bg = t.surface, .rounded = t.radius.md, .border = 1, .border_color = t.border }) {
		};
	};
}

fn void replacing_the_theme_changes_the_colors_of_the_same_tree() {
	App app;
	app.init(mem);
	defer app.free();
	app.set_time((Duration)0);
	entity::create{Card}(&app, { });
	app.frame();
	test::@check(app.root_tree().style.bg == qbui::LIGHT.background);

	app.set_theme(qbui::DARK, (Duration)0);
	test::@check(app.needs_frame());
	app.frame();

	Element* root = app.root_tree();
	Element* card = root.first_child;
	test::@check(root.style.bg == qbui::DARK.background);
	test::@check(card.style.bg == qbui::DARK.surface);
	test::@check(card.style.border_color == qbui::DARK.border);
	test::eq(card.next, null); // the same tree
	test::eq(root.style.p, 8);
}

fn void theme_colors_move_to_the_new_theme() {
	App app;
	app.init(mem);
	defer app.free();
	app.set_time((Duration)0);
	entity::create{Card}(&app, { });
	app.frame();

	app.set_theme(qbui::DARK);
	app.set_time(qbui::THEME_TRANSITION / 2);
	app.frame();
	Color mid = app.root_tree().style.bg;
	test::@check(mid.r < qbui::LIGHT.background.r && mid.r > qbui::DARK.background.r, "between: %d", mid.r);
	Color shadow = app.theme.shadow.color;
	test::@check(
		shadow.a > qbui::LIGHT.shadow.color.a && shadow.a < qbui::DARK.shadow.color.a,
		"between: %d",
		shadow.a
	);
	test::@check(app.needs_frame());

	app.set_time(qbui::THEME_TRANSITION);
	app.frame();
	test::@check(app.root_tree().style.bg == qbui::DARK.background);
	test::@check(!app.needs_frame(), "the transition ended, so no more frames");
}

struct Bare {
	int unused;
}

fn void Bare.render(&self, Cx* cx) {
	cx.box({ .w = 10, .h = 10 });
}

fn void a_new_app_follows_the_system_appearance_until_set_theme_and_fills_the_window_with_it() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Bare} root = entity::create(&app, (Bare) { });
	Stub s = { .is_dark = true, .events = { { .kind = POINTER_MOVE, .x = 1, .y = 1 } } };
	app.set_platform(&s);
	app.add_window(&s, root.index, root.generation);
	app.run();
	test::@check(app.theme.dark);
	test::@check(s.cleared == qbui::DARK.background); // the root has no bg of its own

	app.set_theme(qbui::LIGHT, (Duration)0);
	s.next = 0;
	app.run();
	test::@check(!app.theme.dark); // set_theme stopped following the system
}

struct Clear {
	int unused;
}

fn void Clear.render(&self, Cx* cx) {
	cx.box({ .w = 10, .h = 10, .bg = qbui::rgb(0x336699).alpha(0) });
}

fn void a_root_with_an_invisible_bg_fills_the_window_with_the_theme_background() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Clear} root = entity::create(&app, (Clear) { });
	Stub s = { .events = { { .kind = POINTER_MOVE, .x = 1, .y = 1 } } };
	app.set_platform(&s);
	app.add_window(&s, root.index, root.generation);
	app.set_theme(qbui::LIGHT, (Duration)0);
	app.run();
	test::@check(s.cleared == qbui::LIGHT.background);
}
