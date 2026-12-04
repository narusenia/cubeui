module cubeui::theme_test @test;
import cubeui, cubeui::entity;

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
	entity::create{Card}(&app, { });
	app.frame();
	test::@check(app.root_tree().style.bg == cubeui::LIGHT.background);

	app.set_theme(cubeui::DARK);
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
