module qbui::kit::node_editor_helpers;
import qbui, std::math;

// The widest element tinted as a selection box is, in `widest`.
fn void selection_box_width(Element* e, float* widest) {
	if (e.style.bg.a == 30 && e.style.overlay) *widest = math::max(*widest, e.rect.w);
	for (Element* c = e.first_child; c; c = c.next) selection_box_width(c, widest);
}

module qbui::kit::node_editor_test @test;
import qbui, qbui::kit::node_editor_helpers;

const String NOTO = "../../test/fonts/NotoSansJP.ttf";

fn void nodes_drag_by_their_title_wires_link_ports_and_delete_removes_the_selection() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	kit::NodeEditor editor = kit::node_editor(&app, kit::pan_zoom());
	int a = editor.graph.add("Source", 20, 20, outputs: { "color" });
	int b = editor.graph.add("Blur", 300, 20, { "image" }, { "image" });
	Handle{kit::NodeEditor} h = qbui::create(&app, editor);
	app.set_root(h);
	app.step(800, 500);
	kit::NodeGraph* g = &h.get(&app).graph;

	// a drag on the title moves the node by the pointer's motion
	Element* title = qbui::find_text(app.root_tree(), "Source");
	float x = title.rect.x + 4;
	float y = title.rect.y + 4;
	app.pointer({ .kind = POINTER_DOWN, .x = x, .y = y, .button = qbui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_MOVE, .x = x + 30, .y = y + 10 });
	app.pointer({ .kind = POINTER_UP, .x = x + 30, .y = y + 10, .button = qbui::LEFT_BUTTON });
	app.step();
	// the pressed node came to the front, the end of the list
	a = 1;
	b = 0;
	test::eq(g.nodes[a].title, "Source");
	test::@check(g.nodes[a].selected);
	test::eq(g.nodes[a].x, 50.0);
	test::eq(g.nodes[a].y, 30.0);

	// a wire from Source's output dropped on Blur's input links them
	Measure* out = g.port_at(a, 0, true);
	Measure* in = g.port_at(b, 0, false);
	app.pointer({ .kind = POINTER_DOWN, .x = out.x + 5, .y = out.y + 5, .button = qbui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_MOVE, .x = in.x + 2, .y = in.y + 6 });
	app.step();
	test::@check(g.drag == WIRE);
	app.pointer({ .kind = POINTER_UP, .x = in.x + 2, .y = in.y + 6, .button = qbui::LEFT_BUTTON });
	app.step();
	test::eq(g.links.len(), 1);
	test::eq(g.link_into(b, 0)!!.from, a);

	// a box around Blur selects it alone, and Delete removes it with its link
	Measure* blur = &g.nodes[b].box;
	app.pointer({ .kind = POINTER_DOWN, .x = blur.x - 10, .y = blur.y + blur.h + 10, .button = qbui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_MOVE, .x = blur.x + 20, .y = blur.y + 20 });
	app.pointer({ .kind = POINTER_UP, .x = blur.x + 20, .y = blur.y + 20, .button = qbui::LEFT_BUTTON });
	app.step();
	test::@check(!g.nodes[a].selected && g.nodes[b].selected);
	app.press("delete");
	app.step();
	test::eq(g.nodes.len(), 1);
	test::eq(g.links.len(), 0);
}

fn void selecting_keeps_a_nodes_content_in_place_and_a_box_starts_empty() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	kit::NodeEditor editor = kit::node_editor(&app, kit::pan_zoom());
	editor.graph.add("Source", 20, 20, outputs: { "color" });
	Handle{kit::NodeEditor} h = qbui::create(&app, editor);
	app.set_root(h);
	app.step(800, 500);
	kit::NodeGraph* g = &h.get(&app).graph;

	Element* title = qbui::find_text(app.root_tree(), "Source");
	float x = title.rect.x;
	app.pointer({ .kind = POINTER_DOWN, .x = x + 4, .y = title.rect.y + 4, .button = qbui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_UP, .x = x + 4, .y = title.rect.y + 4, .button = qbui::LEFT_BUTTON });
	app.step();
	test::@check(g.nodes[0].selected);
	test::eq(qbui::find_text(app.root_tree(), "Source").rect.x, x);

	// a press on an empty place: the box has no size until the pointer moves
	app.pointer({ .kind = POINTER_DOWN, .x = 600, .y = 400, .button = qbui::LEFT_BUTTON });
	app.step();
	test::@check(g.drag == BOX);
	float widest = -1;
	node_editor_helpers::selection_box_width(app.root_tree(), &widest);
	test::eq(widest, 0f);
}

fn void the_editor_releases_its_view_with_itself() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	Handle{kit::NodeEditor} h = qbui::create(&app, kit::node_editor(&app));
	Handle{kit::PanZoom} view = h.get(&app).view;
	app.set_root(h);
	app.step(800, 500);

	h.release(&app)!!;
	test::eq(@catch(view.try_get(&app)), qbui::STALE_HANDLE);
}
