module cubeui::input_test @test;
import cubeui, cubeui::entity;

enum Target {
	OUTER,
	INNER,
	OTHER
}
struct Clicks {
	int[3] count;
}
fn void Clicks.update(&self, Cx* cx, Target t) => self.count[t.ordinal]++;
fn void Clicks.render(&self, Cx* cx) {
	entity::Handle{Clicks} me = entity::current(cx);

	cx.@div({ .gap = 10, .align = START }) {
		// 0..50; the inner box covers 10..40
		cx.@div({ .w = 50, .h = 50, .p = 10 }) {
			cx.on_click(me, Target.OUTER);
			cx.@div({ .w = 30, .h = 30 }) {
				cx.on_click(me, Target.INNER);
			};
		};
		// 60..110
		cx.@div({ .w = 50, .h = 50 }) {
			cx.on_click(me, Target.OTHER);
		};
	};
}

macro void click(App* app, float x, float y) {
	app.pointer({ .kind = POINTER_DOWN, .x = x, .y = y });
	app.pointer({ .kind = POINTER_UP, .x = x, .y = y });
}

macro void setup(App* app, entity::Handle{Clicks}* h) {
	app.init(mem);
	*h = entity::create(&app.entities, { });
	app.frame();

	@pool() {
		cubeui::layout(app.root_tree(), 200, 100, tmem);
	};
}

fn void only_the_topmost_element_gets_the_click() {
	App app;
	entity::Handle{Clicks} h;
	setup(&app, &h);
	defer app.free();

	click(&app, 20, 20); // inside both: the inner box is on top
	click(&app, 5, 5); // only the outer box
	click(&app, 70, 20);
	app.deliver_messages();

	Clicks* c = h.get(&app.entities)!!;
	test::eq(c.count[Target.INNER.ordinal], 1);
	test::eq(c.count[Target.OUTER.ordinal], 1);
	test::eq(c.count[Target.OTHER.ordinal], 1);
}

fn void release_on_another_element_is_not_a_click() {
	App app;
	entity::Handle{Clicks} h;
	setup(&app, &h);
	defer app.free();

	app.pointer({ .kind = POINTER_DOWN, .x = 5, .y = 5 });
	app.pointer({ .kind = POINTER_UP, .x = 70, .y = 20 });
	app.deliver_messages();

	Clicks* c = h.get(&app.entities)!!;
	test::eq(c.count[Target.OUTER.ordinal] + c.count[Target.OTHER.ordinal], 0);
}

fn void hover_changes_only_when_the_topmost_element_changes() {
	App app;
	entity::Handle{Clicks} h;
	setup(&app, &h);
	defer app.free();

	test::@check(app.pointer({ .kind = POINTER_MOVE, .x = 20, .y = 20 }));
	test::@check(!app.pointer({ .kind = POINTER_MOVE, .x = 25, .y = 25 }));
	test::@check(app.pointer({ .kind = POINTER_MOVE, .x = 5, .y = 5 }));
	test::@check(app.hovered.first_child && app.hovered.click); // the outer box, which holds the inner one
}

struct Bar {
	int unused;
}
fn void Bar.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN }) {
		cx.@div({ .h = 30, .drag = true }) {
			cx.@div({ .w = 20, .h = 20 }) {
			};
		};
		cx.@div({ .h = 50 }) {
		};
	};
}

fn void drag_areas_cover_their_children() {
	App app;
	app.init(mem);
	defer app.free();
	entity::create{Bar}(&app.entities, { });
	app.frame();
	@pool() {
		cubeui::layout(app.root_tree(), 100, 80, tmem);
	};

	test::@check(app.window_area(10, 10) == DRAG); // a child of the bar
	test::@check(app.window_area(50, 10) == DRAG);
	test::@check(app.window_area(50, 50) == NORMAL);
}
