module qbui::element_test @test;
import qbui, qbui::entity, flex, std::io;

struct Panel {
	int unused;
}
fn void Panel.render(&self, Cx* cx) {
	cx.@div({ .flex = ROW, .gap = 10, .p = 5, .align = START, .bg = qbui::rgb(0x202020) }) {
		cx.@div({ .w = 20, .h = 10, .rounded = 4 }) {
		};
		cx.@div({ .grow = 1, .h = 15, .border = 1, .hover = { .bg = qbui::rgb(0xff0000) } }) {
		};
	};
}

struct EarlyPanel {
	int unused;
}

fn void EarlyPanel.side(&self, Cx* cx, bool empty) {
	cx.@div({ .w = 30 }) {
		if (empty) return; // closes the div all the same
		cx.box({ .h = 5 });
	};
}

fn void EarlyPanel.render(&self, Cx* cx) {
	cx.@div({ .flex = ROW }) {
		self.side(cx, true);
		cx.@div({ .grow = 1 }) {
		};
	};
}

fn void a_return_inside_a_div_closes_it_so_later_elements_stay_its_siblings() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{EarlyPanel} h = entity::create(&app, { });
	app.frame();

	Element* row = app.entities.slots[h.index].tree;
	Element* side = row.first_child;
	test::eq(side.first_child, null);
	assert(side.next != null, "the second div is the side's sibling, not its child");
	test::eq(side.next.next, null);
}

fn void macros_build_a_tree_that_lays_out() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Panel} h = entity::create(&app, { });
	app.frame();

	Element* root = app.entities.slots[h.index].tree;
	@pool() {
		qbui::layout(root, 200, 100);
	};

	Element* a = root.first_child;
	Element* b = a.next;
	test::eq(b.next, null);
	test::eq(root.rect.w, 200);
	test::eq(a.rect.x, 5);
	test::eq(a.rect.w, 20);
	test::eq(b.rect.x, 35);
	test::eq(b.rect.w, 160); // grows into the rest: 200 - 2*5 - 20 - 10
	test::eq(b.style.hover.bg.r, 255);
}

fn void dump_matches_snapshot() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Panel} h = entity::create(&app, { });
	app.frame();

	Element* root = app.entities.slots[h.index].tree;
	@pool() {
		qbui::layout(root, 200, 100);

		String expected = "div 0,0 200x100 align=START gap=10 p=5 bg=#202020ff  @element_test.c3:8\n"
			"  div 5,5 20x10 w=20 h=10 rounded=4  @element_test.c3:9\n"
			"  div 35,5 160x15 h=15 grow=1 border=1 hover.bg=#ff0000ff  @element_test.c3:11\n";
		String actual = qbui::dump(root, tmem);
		if (actual != expected) io::printn(actual);
		test::eq(actual, expected);
	};
}

struct Leaves {
	int left;
}
fn void Leaves.render(&self, Cx* cx) {
	cx.@div() {
		cx.box({ .w = 8, .h = 8 });
		cx.textf("%d left", self.left);
	};
}

fn void box_and_textf_make_leaves_where_they_are_called() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Leaves} h = entity::create(&app, { .left = 3 });
	app.frame();

	Element* root = app.entities.slots[h.index].tree;
	Element* box = root.first_child;
	test::eq(box.first_child, null);
	test::eq(box.style.w, 8);
	test::eq(box.line, 97);
	test::eq(box.next.text, "3 left");
}

struct Nudged {
	int unused;
}
fn void Nudged.render(&self, Cx* cx) {
	cx.@div({ .align = START }) {
		cx.@div({ .w = 20, .h = 20, .p = 5, .x = 3, .y = -2 }) {
			cx.box({ .w = 10, .h = 10 });
		};
		cx.box({ .w = 10, .h = 10 });
	};
}

fn void an_offset_moves_the_element_and_its_children_only() {
	App app;
	app.init(mem);
	defer app.free();
	entity::create{Nudged}(&app, { });
	app.frame();

	Element* root = app.root_tree();
	@pool() {
		qbui::layout(root, 100, 100);
	};
	Element* nudged = root.first_child;
	test::eq(nudged.rect.x, 3);
	test::eq(nudged.rect.y, -2);
	test::eq(nudged.first_child.rect.x, 8);
	test::eq(nudged.next.rect.x, 20); // laid out as if the offset were not there
}

fn void one_side_of_padding_and_margin_overrides_the_axis_and_all_sides() {
	qbui::Style s = { .p = 4, .px = 6, .pl = 10, .m = 1, .mt = 3 };
	flex::Style l = s.layout();
	test::@check(l.padding.top == 4 && l.padding.right == 6 && l.padding.bottom == 4 && l.padding.left == 10);
	test::@check(l.margin.top == 3 && l.margin.right == 1 && l.margin.bottom == 1 && l.margin.left == 1);
}

struct Placed {
	Measure port;
	Scroll scroll;
}

fn void Placed.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN, .p = 10, .h = 60, .scroll = &self.scroll }) {
		cx.box({ .h = 40 });
		cx.box({ .w = 8, .h = 8, .x = 5, .measure = &self.port });
		cx.box({ .h = 100 });
	};
}

fn void a_measure_holds_where_the_element_was_laid_out_after_moves_and_scrolling() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Placed} h = entity::create(&app, { });
	app.step(200, 100);
	Placed* p = h.get(&app)!!;
	test::eq(p.port.x, 15f);
	test::eq(p.port.y, 50f);

	p.scroll.y = 30;
	h.notify(&app);
	app.step(200, 100);
	test::eq(p.port.y, 20f);
	test::eq(p.port.w, 8f);
}

fn void margins_on_one_axis_may_be_negative() {
	flex::Style s = (qbui::Style) { .mx = -8, .my = -4 }.layout();
	test::eq(s.margin.left, -8f);
	test::eq(s.margin.top, -4f);
}
