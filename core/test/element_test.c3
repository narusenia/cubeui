module cubeui::element_test @test;
import cubeui, cubeui::entity, flex, std::io;

struct Panel {
	int unused;
}
fn void Panel.render(&self, Cx* cx) {
	cx.@div({ .flex = ROW, .gap = 10, .p = 5, .align = START, .bg = cubeui::rgb(0x202020) }) {
		cx.@div({ .w = 20, .h = 10, .rounded = 4 }) {
		};
		cx.@div({ .grow = 1, .h = 15, .border = 1, .hover = { .bg = cubeui::rgb(0xff0000) } }) {
		};
	};
}

fn void macros_build_a_tree_that_lays_out() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Panel} h = entity::create(&app, { });
	app.frame();

	Element* root = app.entities.slots[h.index].tree;
	@pool() {
		cubeui::layout(root, 200, 100, tmem);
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
		cubeui::layout(root, 200, 100, tmem);

		String expected = "div 0,0 200x100 align=START gap=10 p=5 bg=#202020ff  @element_test.c3:8\n"
			"  div 5,5 20x10 w=20 h=10 rounded=4  @element_test.c3:9\n"
			"  div 35,5 160x15 h=15 grow=1 border=1 hover.bg=#ff0000ff  @element_test.c3:11\n";
		String actual = cubeui::dump(root, tmem);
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
		cx.textf({ }, "%d left", self.left);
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
	test::eq(box.line, 64);
	test::eq(box.next.text, "3 left");
}
