module cubeui::render_test @test;
import cubeui, cubeui::entity;

struct View {
	int renders;
}
fn void View.render(&self, Cx* cx) {
	self.renders++;
	(void)alloc::new_array(cx.elements, int, 64); // stands in for the element tree
}

fn void only_notified_views_render() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{View} a = entity::create(&app, { });
	entity::Handle{View} b = entity::create(&app, { });

	app.frame();
	test::eq(a.get(&app)!!.renders, 1);
	test::eq(b.get(&app)!!.renders, 1);

	a.notify(&app)!!;
	app.frame();
	test::eq(a.get(&app)!!.renders, 2);
	test::eq(b.get(&app)!!.renders, 1);

	app.frame();
	test::eq(a.get(&app)!!.renders, 2);
}

struct Plain {
	int n;
}

fn void entities_without_render_are_skipped() {
	App app;
	app.init(mem);
	defer app.free();
	entity::create{Plain}(&app, { 1 });
	app.frame();
}

fn void app_frees_entities_and_element_arenas() {
	@assert_leak() {
		App app;
		app.init(mem);
		entity::Handle{View} a = entity::create(&app, { });
		entity::create{View}(&app, { });
		app.frame();
		a.release(&app)!!;

		app.free();
	};
}

struct Screen {
	int unused;
}

fn void Screen.render(&self, Cx* cx) {
	cx.@div({ }) {
	};
}

fn void the_root_view_is_the_first_tree_unless_one_is_set() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Screen} first = entity::create(&app, { });
	entity::Handle{Screen} second = entity::create(&app, { });
	app.frame();
	test::eq(app.root_entity(), (int)first.index);

	app.set_root(second);
	test::eq(app.root_entity(), (int)second.index);

	second.release(&app)!!;
	test::eq(app.root_entity(), -1); // released: no root, rather than another entity
}
