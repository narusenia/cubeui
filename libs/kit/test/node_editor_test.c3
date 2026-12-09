module qbui::kit::node_editor_test @test;
import qbui, qbui::entity;

const String NOTO = "../../test/fonts/NotoSansJP.ttf";

fn void nodes_drag_by_their_title_wires_link_ports_and_delete_removes_the_selection() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	entity::Handle{kit::PanZoom} view = entity::create(&app, kit::pan_zoom());
	kit::NodeEditor editor = kit::node_editor(view);
	int a = editor.graph.add("Source", 20, 20, outputs: { "color" });
	int b = editor.graph.add("Blur", 300, 20, { "image" }, { "image" });
	entity::Handle{kit::NodeEditor} h = entity::create(&app, editor);
	app.set_root(h);
	app.step(800, 500);
	kit::NodeGraph* g = &h.get(&app)!!.graph;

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
