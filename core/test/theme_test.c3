module cubeui::theme_test @test;
import cubeui, cubeui::entity, std::time;

struct Card {
	int unused;
}

fn void Card.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	cx.@div({ .bg = t.background, .p = t.space * 2 }) {
		cx.@div({ .bg = t.surface, .rounded = t.radius, .border = 1, .border_color = t.border }) {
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
	test::@check(app.root_tree().style.bg == cubeui::LIGHT.background);

	app.set_theme(cubeui::DARK, (Duration)0);
	test::@check(app.needs_frame());
	app.frame();

	Element* root = app.root_tree();
	Element* card = root.first_child;
	test::@check(root.style.bg == cubeui::DARK.background);
	test::@check(card.style.bg == cubeui::DARK.surface);
	test::@check(card.style.border_color == cubeui::DARK.border);
	test::eq(card.next, null); // the same tree
	test::eq(root.style.p, 16);
}

fn void theme_colors_move_to_the_new_theme() {
	App app;
	app.init(mem);
	defer app.free();
	app.set_time((Duration)0);
	entity::create{Card}(&app, { });
	app.frame();

	app.set_theme(cubeui::DARK);
	app.set_time(cubeui::THEME_TRANSITION / 2);
	app.frame();
	Color mid = app.root_tree().style.bg;
	test::@check(mid.r < cubeui::LIGHT.background.r && mid.r > cubeui::DARK.background.r, "between: %d", mid.r);
	test::@check(app.needs_frame());

	app.set_time(cubeui::THEME_TRANSITION);
	app.frame();
	test::@check(app.root_tree().style.bg == cubeui::DARK.background);
	test::@check(!app.needs_frame(), "the transition ended, so no more frames");
}
