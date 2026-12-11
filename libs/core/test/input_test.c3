module qbui::input_test @test;
import qbui;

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
	Handle{Clicks} me = qbui::current(cx);

	cx.@div({ .gap = 10, .align = START }) {
		// 0..50; the inner box covers 10..40
		cx.@div({ .w = 50, .h = 50, .p = 10 }, cx.on_click(me, Target.OUTER)) {
			cx.@div({ .w = 30, .h = 30 }, cx.on_click(me, Target.INNER)) {
			};
		};
		// 60..110
		cx.@div({ .w = 50, .h = 50 }, cx.on_click(me, Target.OTHER)) {
		};
	};
}

macro void click(App* app, float x, float y) {
	app.pointer({ .kind = POINTER_DOWN, .x = x, .y = y, .button = 1 });
	app.pointer({ .kind = POINTER_UP, .x = x, .y = y, .button = 1 });
}

macro void setup(App* app, Handle{Clicks}* h) {
	app.init(mem);
	*h = qbui::create(app, { });
	app.frame();

	@pool() {
		qbui::layout(app.root_tree(), 200, 100);
	};
}

fn void only_the_topmost_element_gets_the_click() {
	App app;
	Handle{Clicks} h;
	setup(&app, &h);
	defer app.free();

	click(&app, 20, 20); // inside both: the inner box is on top
	click(&app, 5, 5); // only the outer box
	click(&app, 70, 20);
	app.deliver_messages();

	Clicks* c = h.get(&app);
	test::eq(c.count[Target.INNER.ordinal], 1);
	test::eq(c.count[Target.OUTER.ordinal], 1);
	test::eq(c.count[Target.OTHER.ordinal], 1);
}

fn void release_on_another_element_is_not_a_click() {
	App app;
	Handle{Clicks} h;
	setup(&app, &h);
	defer app.free();

	app.pointer({ .kind = POINTER_DOWN, .x = 5, .y = 5, .button = 1 });
	app.pointer({ .kind = POINTER_UP, .x = 70, .y = 20, .button = 1 });
	app.deliver_messages();

	Clicks* c = h.get(&app);
	test::eq(c.count[Target.OUTER.ordinal] + c.count[Target.OTHER.ordinal], 0);
}

fn void hover_changes_only_when_the_topmost_element_changes() {
	App app;
	Handle{Clicks} h;
	setup(&app, &h);
	defer app.free();

	test::@check(app.pointer({ .kind = POINTER_MOVE, .x = 20, .y = 20 }));
	test::@check(!app.pointer({ .kind = POINTER_MOVE, .x = 25, .y = 25 }));
	test::@check(app.pointer({ .kind = POINTER_MOVE, .x = 5, .y = 5 }));
	test::@check(app.window.hovered.first_child && app.window.hovered.on); // the outer box, which holds the inner one
}

struct Bar {
	int unused;
}
fn void Bar.update(&self, Cx* cx, int msg) {
}

fn void Bar.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN }) {
		cx.@div({ .h = 30, .drag = true }) {
			cx.@div({ .w = 20, .h = 20 }) {
			};
			cx.@div({ .w = 20, .h = 20 }, cx.on_click(qbui::current{Bar}(cx), 1)) {
				cx.@div({ .w = 10, .h = 10 }) {
				};
			};
		};
		cx.@div({ .h = 50 }) {
		};
	};
}

fn void drag_areas_cover_their_children_except_buttons() {
	App app;
	app.init(mem);
	defer app.free();
	qbui::create{Bar}(&app, { });
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 100, 80);
	};

	test::@check(app.window_area(10, 10) == DRAG); // a child of the bar
	test::@check(app.window_area(50, 10) == DRAG);
	test::@check(app.window_area(50, 50) == NORMAL);
	test::@check(app.window_area(25, 5) == NORMAL); // a button in the bar, through its child
	test::@check(app.window_area(35, 15) == NORMAL);
}

struct Editor {
	uint[4] keys;
	int n;
	int renders;
}

fn void Editor.render(&self, Cx* cx) {
	self.renders++;
	cx.@div({ }, cx.on_key_down(&Editor.pressed)) {
	};
}

fn void Editor.pressed(&self, Cx* cx, KeyEvent event) => self.keys[self.n++] = event.key;

fn void key_presses_reach_the_root_element_as_messages() {
	App app;
	app.init(mem);
	defer app.free();
	Handle{Editor} h = qbui::create(&app, { });
	app.frame();

	test::@check(app.key({ .kind = KEY_DOWN, .key = (Key)'a' }));
	test::@check(!app.key({ .kind = KEY_UP, .key = (Key)'a' })); // no on_key_up
	test::@check(app.key({ .kind = KEY_DOWN, .key = (Key)'b' }));
	Editor* editor = h.get(&app);
	test::eq(editor.n, 0); // nothing runs until the frame

	test::@check(app.needs_frame());
	app.frame();
	test::eq(editor.keys[:2], (uint[]) { 'a', 'b' });
	test::eq(editor.renders, 2);
}

fn void key_presses_without_handlers_are_dropped() {
	App app;
	app.init(mem);
	defer app.free();
	test::@check(!app.key({ .kind = KEY_DOWN, .key = (Key)'a' })); // no root view yet

	qbui::create{Plain}(&app, { });
	app.frame();
	test::@check(!app.key({ .kind = KEY_DOWN, .key = (Key)'a' }));
	test::@check(!app.needs_frame());
}

struct Plain {
	int unused;
}

fn void Plain.render(&self, Cx* cx) {
	cx.@div({ }) {
	};
}

struct PassThroughView {
	int under_clicks;
	int overlay_btn_clicks;
}

fn void PassThroughView.update(&self, Cx* cx, int msg) {
	(void)cx;
	if (msg == 1) self.under_clicks++;
	if (msg == 2) self.overlay_btn_clicks++;
}

fn void PassThroughView.render(&self, Cx* cx) {
	Handle{PassThroughView} me = qbui::current(cx);
	cx.@div({ .w = 200, .h = 100 }) {
		// Full-pane click-through overlay (NONE): clicks pass through both overlay and its child.
		cx.@div({ .w = 200, .h = 100, .overlay = true, .z = 2, .pointer_events = NONE }) {
			cx.@div({ .w = 80, .h = 40 }, cx.on_click(me, 2)) {
			};
		};
		// Floating HUD bar (BOX_NONE): empty area passes through, child button at x=120..180 receives clicks.
		cx.@div({ .w = 200, .h = 40, .pl = 120, .overlay = true, .z = 3, .pointer_events = BOX_NONE }) {
			cx.@div({ .w = 60, .h = 30 }, cx.on_click(me, 2)) {
			};
		};
		// Underlying interactive surface.
		cx.@div({ .w = 200, .h = 100 }, cx.on_click(me, 1)) {
		};
	};
}

fn void pointer_events_none_and_box_none_pass_clicks_through() {
	App app;
	app.init(mem);
	defer app.free();
	Handle{PassThroughView} h = qbui::create{PassThroughView}(&app, { });
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 200, 100);
	};

	// Click over NONE overlay + its child -> passes straight through to underlying surface.
	click(&app, 30, 15);
	// Click over BOX_NONE empty padding area -> passes through to underlying surface.
	click(&app, 100, 15);
	// Click over BOX_NONE child button -> hits the button, not the underlying surface.
	click(&app, 140, 15);
	app.deliver_messages();

	PassThroughView* v = h.get(&app);
	test::eq(v.under_clicks, 2);
	test::eq(v.overlay_btn_clicks, 1);
}
