module qbui::kit::split_test @test;
import qbui, qbui::kit, qbui::entity, std::time;

struct Panes {
	entity::Handle{kit::Split} split;
}

fn void Panes.render(&self, Cx* cx) {
	kit::@split(cx, self.split ; int pane) {
		cx.box({ .grow = 1 });
	};
}

macro void @step(App* app) {
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 400, 300, tmem, &app.fonts);
	};
}

macro void pointer(App* app, EventKind kind, float x) {
	app.pointer({ .kind = kind, .x = x, .y = 10, .button = qbui::LEFT_BUTTON });
	@step(app);
}

fn void dragging_a_splitter_keeps_both_panes_at_their_minimum_sizes() {
	App app;
	app.init(mem);
	defer app.free();
	app.set_time((Duration)0);
	entity::Handle{kit::Split} split = entity::create(&app, kit::split(150, min: 100, min_other: 120));
	entity::Handle{Panes} panes = entity::create(&app, (Panes) { split });
	app.set_root(panes);
	@step(&app);
	@step(&app); // the split renders again at the size layout gave it

	Element* row = app.root_tree();
	Element* first = row.first_child;
	test::eq(first.rect.w, 150f);
	Element* bar = first.next;
	float x = bar.rect.x + 2;
	pointer(&app, POINTER_DOWN, x);
	pointer(&app, POINTER_MOVE, x + 40);
	test::eq(app.root_tree().first_child.rect.w, 190f);
	float at = app.root_tree().first_child.next.rect.x + 2;
	app.pointer({ .kind = POINTER_MOVE, .x = at + 5, .y = 10, .button = qbui::LEFT_BUTTON });
	pointer(&app, POINTER_MOVE, at + 10); // two moves before one layout
	test::eq(app.root_tree().first_child.rect.w, 200f);
	pointer(&app, POINTER_MOVE, x - 1000);
	test::eq(app.root_tree().first_child.rect.w, 100f);
	pointer(&app, POINTER_MOVE, x + 1000);
	pointer(&app, POINTER_UP, x + 1000);
	Element* second = app.root_tree().first_child.next.next;
	test::eq(app.root_tree().first_child.rect.w, 400f - kit::SPLITTER - 120);
	test::eq(second.rect.w, 120f);
}

fn void a_collapsed_split_shows_only_the_other_pane() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{kit::Split} split = entity::create(&app, kit::split(100, sized: SECOND, vertical: true));
	entity::Handle{Panes} panes = entity::create(&app, (Panes) { split });
	app.set_root(panes);
	@step(&app);
	test::eq(app.root_tree().first_child.next.next.rect.h, 100f); // the bottom pane

	split.get(&app)!!.collapsed = true;
	(void)split.notify(&app);
	@step(&app);
	Element* only = app.root_tree().first_child;
	test::eq(only.rect.h, 300f);
	test::eq(only.next, null);
}
