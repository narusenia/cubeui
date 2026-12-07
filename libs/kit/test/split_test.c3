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

struct PaddedPanes {
	entity::Handle{kit::Split} split;
}

fn void PaddedPanes.render(&self, Cx* cx) {
	kit::@split(cx, self.split, { .grow = 1, .p = 20 } ; int pane) {
		cx.box({ .grow = 1 });
	};
}

fn void a_padded_split_keeps_its_panes_inside_the_padding() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{kit::Split} split = entity::create(&app, kit::split(1000, min: 50, min_other: 100));
	entity::Handle{PaddedPanes} panes = entity::create(&app, (PaddedPanes) { split });
	app.set_root(panes);
	@step(&app);
	@step(&app);
	test::eq(split.get(&app)!!.shown_size(), 400 - 40 - kit::SPLITTER - 100f);
}

fn void collapsing_a_split_while_its_splitter_is_dragged_ends_the_drag() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{kit::Split} split = entity::create(&app, kit::split(150));
	entity::Handle{Panes} panes = entity::create(&app, (Panes) { split });
	app.set_root(panes);
	@step(&app);
	@step(&app);
	pointer(&app, POINTER_DOWN, app.root_tree().first_child.next.rect.x + 2);
	kit::Split* s = split.get(&app)!!;
	test::@check(s.dragging);
	s.update(null, kit::SplitToggle.TOGGLE);
	test::@check(!s.dragging);
}

fn void kit::Split.line_skin(&self, Cx* cx) {
	kit::headless::@splitter(cx, self, { .justify = CENTER } ; bool active) {
		cx.box({ .w = 1, .bg = active ? (Color) { 1, 0, 0, 1 } : (Color) { 0, 0, 0, 1 } });
	};
}

fn void a_splitter_skin_draws_a_thin_line_that_lights_up_under_the_pointer() {
	App app;
	app.init(mem);
	defer app.free();
	kit::Split s = kit::split(150);
	s.skin = &kit::Split.line_skin;
	entity::Handle{kit::Split} split = entity::create(&app, s);
	entity::Handle{Panes} panes = entity::create(&app, (Panes) { split });
	app.set_root(panes);
	@step(&app);
	@step(&app);
	Element* bar = app.root_tree().first_child.next;
	test::eq(bar.rect.w, kit::SPLITTER);
	test::eq(bar.first_child.rect.w, 1f);
	test::eq(bar.first_child.rect.x, bar.rect.x + 2);
	test::eq(bar.first_child.style.bg.r, 0f);
	pointer(&app, POINTER_MOVE, bar.rect.x + 4); // over the grip, beside the line
	test::eq(app.root_tree().first_child.next.first_child.style.bg.r, 1f);
}

fn void an_app_changes_the_splitter_color_in_its_look() {
	App app;
	app.init(mem);
	defer app.free();
	kit::Split s = kit::split(150);
	s.look_of = &red_splitter;
	entity::Handle{kit::Split} split = entity::create(&app, s);
	entity::Handle{Panes} panes = entity::create(&app, (Panes) { split });
	app.set_root(panes);
	@step(&app);
	Element* bar = app.root_tree().first_child.next;
	test::eq(bar.rect.x, 150f);
	test::eq(bar.rect.w, kit::SPLITTER);
	test::eq(bar.style.bg.r, 1f);
}

module qbui::kit::split_test;
import qbui, qbui::kit;

// An app's own look: the kit's, with a red splitter.
fn kit::SplitLook red_splitter(Theme* t) {
	kit::SplitLook look = kit::split_look(t);
	look.splitter.bg = { 1, 0, 0, 1 };
	return look;
}
