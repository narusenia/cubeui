module qbui::kit::collapsible_test;
import qbui;

// A section the app opens and closes, with lines of reasoning inside.
struct Reasoning {
	bool open;
	Measure content;
	int toggles;
}

fn void Reasoning.toggle(&self, Cx* cx) {
	self.open = !self.open;
	self.toggles++;
}

fn void Reasoning.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN, .w = 300 }) {
		kit::@collapsible(cx, "Thought for 3 seconds", self.open, cx.on_click(&Reasoning.toggle), &self.content) {
			for (int i = 0; i < 4; i++) cx.box({ .h = 20 });
			cx.text("the last line");
		};
		cx.text("after");
	};
}

module qbui::kit::collapsible_test @test;
import qbui, qbui::entity, std::time, std::math;

const String NOTO = "../../test/fonts/NotoSansJP.ttf";

fn void a_click_and_enter_toggle_it_and_closed_content_is_not_in_the_tree() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	app.set_time((Duration)0);
	entity::Handle{Reasoning} h = entity::create(&app, (Reasoning) { });
	app.set_root(h);
	app.step();
	test::@check(qbui::find_text(app.root_tree(), "the last line") == null);

	app.click_element(qbui::find_text(app.root_tree(), "Thought for 3 seconds"));
	test::@check(h.get(&app)!!.open);
	test::@check(qbui::find_text(app.root_tree(), "the last line") != null);

	app.press("enter"); // the header kept the focus from the click
	test::eq(h.get(&app)!!.toggles, 2);
	app.set_time(kit::headless::COLLAPSE_TIME * 2);
	app.step();
	test::@check(qbui::find_text(app.root_tree(), "the last line") == null, "gone once it has closed");
}

fn void its_height_moves_between_closed_and_the_contents() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	app.set_time((Duration)0);
	entity::Handle{Reasoning} h = entity::create(&app, (Reasoning) { .open = true });
	app.set_root(h);
	app.step();
	float full = h.get(&app)!!.content.h;
	test::@check(full > 80, "measured: four boxes and a line");
	float after = qbui::find_text(app.root_tree(), "after").rect.y;

	h.get(&app)!!.open = false;
	h.notify(&app);
	app.set_time(kit::headless::COLLAPSE_TIME / 2);
	app.step(); // the close starts now
	app.set_time(kit::headless::COLLAPSE_TIME);
	app.step();
	float halfway = qbui::find_text(app.root_tree(), "after").rect.y;
	test::@check(
		halfway < after && halfway > after - full,
		"closing: %f between %f and %f",
		halfway,
		after - full,
		after
	);

	app.set_time(kit::headless::COLLAPSE_TIME * 3);
	app.step();
	test::@check(qbui::find_text(app.root_tree(), "the last line") == null);
	test::@check(math::abs(qbui::find_text(app.root_tree(), "after").rect.y - (after - full)) < 0.01f);
}

fn void opening_again_starts_from_closed_not_from_the_full_height() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	app.set_time((Duration)0);
	entity::Handle{Reasoning} h = entity::create(&app, (Reasoning) { });
	app.set_root(h);
	app.step();
	float closed = qbui::find_text(app.root_tree(), "after").rect.y;
	app.click_element(qbui::find_text(app.root_tree(), "Thought for 3 seconds")); // open
	app.set_time(kit::headless::COLLAPSE_TIME * 2);
	app.step();
	app.click_element(qbui::find_text(app.root_tree(), "Thought for 3 seconds")); // close
	app.set_time(kit::headless::COLLAPSE_TIME * 4);
	app.step();
	app.click_element(qbui::find_text(app.root_tree(), "Thought for 3 seconds")); // open again, time still
	test::eq(qbui::find_text(app.root_tree(), "after").rect.y, closed);
}
