module qbui::kit::tool_call_test;
import qbui, std::time;

// One tool call in each state, and whether its details are open.
struct Calls {
	kit::ToolState state;
	bool open;
	int toggles;
}

fn void Calls.toggle(&self, Cx* cx) {
	self.open = !self.open;
	self.toggles++;
}

fn void Calls.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN, .w = 400 }) {
		kit::ToolCall call = { "read_file", "src/main.c3", self.state, 1200 * time::MS };
		kit::@tool_call(cx, call, self.open, cx.on_click(&Calls.toggle)) {
			cx.text("370 lines");
		};
	};
}

module qbui::kit::tool_call_test @test;
import qbui, qbui::entity, std::time;

const String NOTO = "../../test/fonts/NotoSansJP.ttf";

fn void each_state_shows_its_mark_and_only_a_running_call_animates() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	app.set_time((Duration)0);
	entity::Handle{Calls} h = entity::create(&app, (Calls) { .state = RUNNING });
	app.set_root(h);
	app.step();
	test::@check(app.entities.slots[h.index].dirty, "a running call animates");
	test::@check(qbui::find_text(app.root_tree(), "1.2s") == null, "no time while it runs");
	test::eq(qbui::find_text(app.root_tree(), "read_file").runs.len, "read_file".len); // shimmering

	h.get(&app)!!.state = DONE;
	h.notify(&app);
	app.step();
	test::@check(!app.entities.slots[h.index].dirty, "a finished call does not");
	test::@check(qbui::find_text(app.root_tree(), "1.2s") != null);
	test::eq(qbui::find_text(app.root_tree(), "read_file").runs.len, 0);
}

fn void its_header_opens_the_details() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	entity::Handle{Calls} h = entity::create(&app, (Calls) { .state = DONE });
	app.set_root(h);
	app.step();
	test::@check(qbui::find_text(app.root_tree(), "370 lines") == null);
	app.click_element(qbui::find_text(app.root_tree(), "read_file"));
	test::@check(h.get(&app)!!.open);
	test::@check(qbui::find_text(app.root_tree(), "370 lines") != null);
}
