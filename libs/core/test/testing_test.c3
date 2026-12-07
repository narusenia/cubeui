module qbui::testing_test @test;
import qbui, qbui::entity;

const String NOTO = "../../test/fonts/NotoSansJP.ttf";

struct Tally {
	int count;
	String typed;
}

fn void Tally.add(&self, Cx* cx) => self.count++;

fn void Tally.typed_text(&self, Cx* cx, TextEvent event) => self.typed = event.text.len ? "yes" : "";

fn void Tally.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN, .align = START }, cx.on_key("primary+shift+a", &Tally.add)) {
		cx.textf("%d", self.count);
		cx.@div(
			{ .p = 8, .focusable = true, .text_caret = true },
			cx.on_click(&Tally.add),
			cx.on_text(&Tally.typed_text)
		) {
			cx.text("Add");
		};
	};
}

fn void step_lays_text_out_with_the_apps_fonts_and_input_helpers_run_handlers() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	entity::Handle{Tally} h = entity::create(&app, (Tally) { });
	app.set_root(h);
	app.step(300, 200);

	Element* label = qbui::find_text(app.root_tree(), "Add");
	test::@check(label != null && label.rect.w > 0, "the text has a size");
	test::@check(qbui::find_text(app.root_tree(), "Remove") == null);
	app.click_element(label);
	test::eq(h.get(&app)!!.count, 1);
	test::@check(qbui::find_text(app.root_tree(), "1") != null);

	app.press("primary+shift+a");
	test::eq(h.get(&app)!!.count, 2);
	app.type_text("x");
	test::eq(h.get(&app)!!.typed, "yes"); // the click gave the box the focus

	h.@update(&app ; Cx* cx, Tally* t) {
		t.add(cx);
	};
	test::@check(app.needs_frame());
	app.step();
	test::@check(qbui::find_text(app.root_tree(), "3") != null);
	test::eq(app.window.step_size.x, 300f); // a step without a size keeps the last one

	// the body's parameter types may be left out
	h.@change(&app ; t) {
		t.count = 10;
	};
	h.@update(&app ; cx, t) {
		t.add(cx);
	};
	app.step();
	test::@check(qbui::find_text(app.root_tree(), "11") != null);
}
