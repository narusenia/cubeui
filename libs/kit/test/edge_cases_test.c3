module qbui::kit::edge_cases;
import qbui, qbui::entity;

struct MenuWin {
	entity::Handle{kit::MenuBar} bar;
}

fn void MenuWin.render(&self, Cx* cx) {
	MenuItem[] a = { { .label = "a1" }, { .label = "a2" }, { .label = "a3" }, { .label = "a4" }, { .label = "a5" } };
	MenuItem[] b = { { .label = "b1" }, { .label = "b2" } };
	MenuItem[] file = { { .label = "A", .items = a }, { .label = "B", .items = b } };
	cx.set_menu_bar({ { .label = "File", .items = file } });
	cx.@div({ .flex = COLUMN, .align = START }) {
		cx.view(self.bar);
	};
}

module qbui::kit::edge_cases_test @test;
import qbui, qbui::entity, qbui::kit::edge_cases, std::io, std::time;

const String NOTO = "../../test/fonts/NotoSansJP.ttf";

fn void menu_enter_after_hovering_a_shorter_submenu() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	entity::Handle{kit::MenuBar} bar = entity::create(&app, kit::menu_bar());
	entity::Handle{edge_cases::MenuWin} h = entity::create(&app, (edge_cases::MenuWin) { .bar = bar });
	app.set_root(h);
	app.step();
	app.step();
	Element* file = app.root_tree().first_child.first_child;
	app.click(file.rect.x + 5, file.rect.y + 5);
	app.step();
	kit::MenuBar* b = bar.get(&app)!!;
	app.press("down"); // A
	app.press("right"); // into A, on a1
	app.press("down");
	app.press("down");
	app.press("down"); // a4
	test::eq(b.open_sub[0], 1);
	test::eq(b.highlight[1], 4);
	Element* item_b = qbui::find_text(app.root_tree(), "B ›");
	test::@check(item_b != null, "B item");
	app.pointer({ .kind = POINTER_MOVE, .x = item_b.rect.x + 3, .y = item_b.rect.y + 3 });
	app.step();
	test::eq(b.open_sub[0], 2); // B's submenu, 2 items, while highlight[1] is still 4
	app.press("enter"); // items[3] of a 2-item slice
}

fn void node_editor_delete_during_wire_drag() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	entity::Handle{kit::PanZoom} view = entity::create(&app, kit::pan_zoom());
	kit::NodeEditor editor = kit::node_editor(view);
	editor.graph.add("Source", 20, 20, outputs: { "color" });
	editor.graph.add("Blur", 300, 20, { "image" }, { "image" });
	entity::Handle{kit::NodeEditor} h = entity::create(&app, editor);
	app.set_root(h);
	app.step(800, 500);
	kit::NodeGraph* g = &h.get(&app)!!.graph;
	Element* title = qbui::find_text(app.root_tree(), "Source");
	app.click(title.rect.x + 4, title.rect.y + 4); // selects Source, raised to index 1
	test::eq(g.nodes[1].title, "Source");
	Measure* out = g.port_at(1, 0, true);
	app.pointer({ .kind = POINTER_DOWN, .x = out.x + 5, .y = out.y + 5, .button = qbui::LEFT_BUTTON });
	app.step();
	test::@check(g.drag == WIRE);
	app.press("delete");
	test::@check(!(g.drag == WIRE && g.wire_node >= g.nodes.len()), "wire drag from a deleted node");
}

fn void curve_editor_delete_during_key_drag() {
	App app;
	app.init(mem);
	defer app.free();
	kit::PanZoom view = kit::pan_zoom(100, flip_y: true);
	view.x.offset = -0.5;
	view.y.offset = 2.5;
	kit::CurveEditor ed = kit::curve_editor(
		entity::create(&app, view),
		frame: 0.1,
		value_step: 0.1,
		style: { .w = 400 + kit::RULER + 2, .h = 300 + kit::RULER + 2 }
	);
	ed.edit.add(
		"x",
		{ 255, 0, 0, 255 },
		kit::headless::keyframe(0, 0, interp: LINEAR),
		kit::headless::keyframe(1, 1, interp: LINEAR),
		kit::headless::keyframe(2, 0, interp: LINEAR)
	);
	entity::Handle{kit::CurveEditor} h = entity::create(&app, ed);
	app.set_root(h);
	app.step();
	float edge = kit::RULER + 1;
	app.pointer({ .kind = POINTER_DOWN, .x = edge + 250, .y = edge + 250, .button = qbui::LEFT_BUTTON });
	app.step();
	kit::CurveEdit* edit = &h.get(&app)!!.edit;
	app.press("delete");
	app.pointer({ .kind = POINTER_MOVE, .x = edge + 270, .y = edge + 240, .button = qbui::LEFT_BUTTON });
	app.step(); // move_keys reads keys[2] of 2
}

struct Holder {
	entity::Handle{kit::Scrubber} scrubber;
}

fn void Holder.render(&self, Cx* cx) {
	cx.@div({ .w = 300, .flex = ROW }) {
		cx.view(self.scrubber);
	};
}

macro kit::Scrubber* @xyz(App* app) {
	app.init(mem);
	app.load_font(NOTO)!!;
	app.set_time((Duration)0);
	entity::Handle{kit::Scrubber} s = entity::create(
		app,
		kit::scrubbers({ { .value = 1, .label = "X" }, { .value = 2, .label = "Y" }, { .value = 3, .label = "Z" } })
	);
	entity::Handle{Holder} h = entity::create(app, (Holder) { .scrubber = s });
	app.set_root(h);
	app.step();
	return s.get(app)!!;
}

fn void scrubber_enter_and_tab_in_one_batch() {
	App app;
	defer app.free();
	kit::Scrubber* s = @xyz(&app);
	Element* x = qbui::find_text(app.root_tree(), "X").parent;
	app.click(x.rect.x + x.rect.w / 2, 10);
	test::eq(s.editing, 0);
	Chord enter = qbui::chord("enter")!!;
	Chord tab = qbui::chord("tab")!!;
	app.key({ .kind = KEY_DOWN, .key = enter.key });
	app.key({ .kind = KEY_DOWN, .key = tab.key });
	app.step(); // type_next after stop_typing: close_input on a released field
}

fn void scrubber_editing_axis_keeps_its_width() {
	App app;
	defer app.free();
	kit::Scrubber* s = @xyz(&app);
	float y_before = qbui::find_text(app.root_tree(), "Y").parent.rect.x;
	Element* x = qbui::find_text(app.root_tree(), "X").parent;
	app.click(x.rect.x + x.rect.w / 2, 10);
	test::eq(s.editing, 0);
	float y_after = qbui::find_text(app.root_tree(), "Y").parent.rect.x;
	test::eq_approx(y_after, y_before, delta: 0.5);
}

struct Chat {
	entity::Handle{kit::PromptInput} prompt;
}

fn void Chat.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN, .align = START }) {
		cx.@div({ .flex = COLUMN, .w = 360 }) {
			cx.view(self.prompt);
		};
	};
}

fn void prompt_remove_clicked_twice_in_one_batch() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	entity::Handle{kit::PromptInput} prompt = entity::create(&app, kit::prompt_input(&app, "Ask", max_lines: 4));
	entity::Handle{Chat} h = entity::create(&app, (Chat) { .prompt = prompt });
	app.set_root(h);
	app.step();
	prompt.get(&app)!!.attach("/tmp/a.txt");
	prompt.notify(&app);
	app.step();
	Element* button = qbui::find_text(app.root_tree(), "a.txt").next;
	float bx = button.rect.x + button.rect.w / 2;
	float by = button.rect.y + button.rect.h / 2;
	for (int n = 0; n < 2; n++) {
		app.pointer({ .kind = POINTER_DOWN, .x = bx, .y = by, .button = qbui::LEFT_BUTTON });
		app.pointer({ .kind = POINTER_UP, .x = bx, .y = by, .button = qbui::LEFT_BUTTON });
	}
	app.step(); // remove_attachment(0) twice
}

fn void timecode_with_a_fraction_of_a_frame_per_second() {
	@pool() {
		test::eq(kit::headless::timecode(1.0, 0.4), "0:00:00"); // under one frame a second: whole seconds
	};
}

fn void connect_in_a_layered_graph_is_not_exponential() {
	kit::NodeGraph g;
	defer g.free();
	// layers of two nodes, each with two inputs fed by both nodes of the layer before
	int layers = 40; // 2^40 paths: walking each would not end
	for (int i = 0; i < layers * 2; i++) g.add("n", 0, 0, { "a", "b" }, { "o" });
	for (int l = 1; l < layers; l++) {
		for (int k = 0; k < 2; k++) {
			int to = l * 2 + k;
			g.connect((l - 1) * 2, 0, to, 0);
			g.connect((l - 1) * 2 + 1, 0, to, 1);
		}
	}
	int end = g.add("end", 0, 0, { }, { "o" });
	test::@check(g.connect(end, 0, 0, 0)); // reaches(0, end) walks every path down the layers
}
