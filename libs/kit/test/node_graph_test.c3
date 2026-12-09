module qbui::kit::node_graph_test @test;
import qbui;

fn void links_replace_an_inputs_old_link_and_refuse_loops() {
	kit::headless::NodeGraph g;
	defer g.free();
	int a = g.add("A", 0, 0, outputs: { "out" });
	int b = g.add("B", 200, 0, { "in" }, { "out" });
	int c = g.add("C", 400, 0, { "in", "mix" });

	test::@check(g.connect(a, 0, b, 0));
	test::@check(g.connect(b, 0, c, 0));
	test::@check(g.connect(a, 0, c, 0), "an output feeds several inputs; c's input takes the newer link");
	test::eq(g.links.len(), 2);
	test::eq(g.link_into(c, 0)!!.from, a);

	test::@check(!g.connect(b, 0, b, 0), "a node cannot feed itself");
	int d = g.add("D", 0, 200, { "in" }, { "out" });
	test::@check(g.connect(b, 0, d, 0));
	test::@check(!g.connect(d, 0, b, 0), "d -> b would close b -> d");
}

fn void deleting_a_node_drops_its_links_and_renumbers_the_rest() {
	kit::headless::NodeGraph g;
	defer g.free();
	int a = g.add("A", 0, 0, outputs: { "out" });
	int b = g.add("B", 200, 0, { "in" }, { "out" });
	int c = g.add("C", 400, 0, { "in" });
	g.connect(a, 0, b, 0);
	g.connect(b, 0, c, 0);
	g.connect(a, 0, c, 0);

	g.select(b);
	g.delete_selected();
	test::eq(g.nodes.len(), 2);
	test::eq(g.nodes[1].title, "C");
	test::eq(g.links.len(), 1);
	test::eq(g.links[0].from, 0);
	test::eq(g.links[0].to, 1);
}

fn void selection_toggles_with_add_moves_together_and_takes_a_box() {
	kit::headless::NodeGraph g;
	defer g.free();
	g.add("A", 0, 0);
	g.add("B", 100, 0);
	g.add("C", 200, 0);
	foreach (i, &n : g.nodes) n.box = { .w = 50, .h = 40, .x = (float)i * 100, .y = 10 };

	g.select(0);
	g.select(2, add: true);
	g.move_selected(5, -3);
	test::eq(g.nodes[0].x, 5.0);
	test::eq(g.nodes[1].x, 100.0);
	test::eq(g.nodes[2].y, -3.0);
	g.select(2, add: true);
	test::@check(!g.nodes[2].selected, "add toggles");

	g.select_box(160, 60, 120, 0); // meets B only, drawn up and to the left
	test::@check(!g.nodes[0].selected && g.nodes[1].selected && !g.nodes[2].selected);
}

fn void a_wire_links_to_the_nearest_port_of_the_other_kind_and_an_input_lets_its_link_go() {
	kit::headless::NodeGraph g;
	defer g.free();
	int a = g.add("A", 0, 0, outputs: { "out" });
	int b = g.add("B", 200, 0, { "in" });
	int c = g.add("C", 200, 100, { "in" });
	*g.port_at(a, 0, true) = { .x = 95, .y = 45, .w = 10, .h = 10 }; // centered at 100, 50
	*g.port_at(b, 0, false) = { .x = 195, .y = 45, .w = 10, .h = 10 };
	*g.port_at(c, 0, false) = { .x = 195, .y = 145, .w = 10, .h = 10 };

	g.start_wire(a, 0, true, 100, 50);
	test::@check(!g.end_wire(300, 300, 12), "nothing near");
	test::eq(g.links.len(), 0);

	g.start_wire(a, 0, true, 100, 50);
	test::@check(g.end_wire(203, 52, 12));
	test::eq(g.link_into(b, 0)!!.from, a);

	// pulling b's input moves the link: the wire comes from a's output and lands on c
	g.start_wire(b, 0, false, 200, 50);
	test::@check(!@ok(g.link_into(b, 0)), "the link came loose");
	test::@check(g.wire_output && g.wire_node == a);
	test::@check(g.end_wire(199, 151, 12));
	test::eq(g.link_into(c, 0)!!.from, a);
	test::eq(g.links.len(), 1);
}

fn void a_raised_node_goes_last_and_its_links_follow() {
	kit::headless::NodeGraph g;
	defer g.free();
	int a = g.add("A", 0, 0, outputs: { "out" });
	int b = g.add("B", 200, 0, { "in" }, { "out" });
	int c = g.add("C", 400, 0, { "in" });
	g.connect(a, 0, b, 0);
	g.connect(b, 0, c, 0);

	test::eq(g.raise(a), 2);
	test::eq(g.nodes[2].title, "A");
	test::eq(g.nodes[0].title, "B");
	test::eq(g.link_into(0, 0)!!.from, 2); // B's input still comes from A
	test::eq(g.link_into(1, 0)!!.from, 0); // C's from B
}
