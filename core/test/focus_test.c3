module cubeui::focus_test @test;
import cubeui, cubeui::entity;

struct Field {
	int keys;
	bool focused; // has_focus, as the last render saw it
}

fn void Field.render(&self, Cx* cx) {
	self.focused = cx.has_focus();
	cx.@div({ .w = 50, .h = 20, .focusable = true }) {
	};
}

fn void Field.key(&self, Cx* cx, KeyEvent event) {
	if (event.down) self.keys++;
}

alias FieldHandle = entity::Handle{Field};

struct Form {
	FieldHandle a, b;
	int keys;
}

// field a covers x 0..50, field b 50..100, and a plain box 100..150
fn void Form.render(&self, Cx* cx) {
	cx.@div({ .align = START }) {
		cx.view(self.a);
		cx.view(self.b);
		cx.@div({ .w = 50, .h = 20 }) {
		};
	};
}

fn void Form.key(&self, Cx* cx, KeyEvent event) {
	if (event.down) self.keys++;
}

alias FormHandle = entity::Handle{Form};

// The fields are created first, so the form is the root only because nothing places it.
macro FormHandle @open(App* app) {
	app.init(mem);
	FieldHandle a = entity::create(app, (Field) { });
	FieldHandle b = entity::create(app, (Field) { });
	FormHandle form = entity::create(app, { .a = a, .b = b });
	@settle(app);
	return form;
}

macro void @settle(App* app) {
	app.frame();
	@pool() {
		cubeui::layout(app.root_tree(), 200, 100, tmem);
	};
}

macro void press(App* app, float x) {
	app.pointer({ .kind = POINTER_DOWN, .x = x, .y = 5, .button = cubeui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_UP, .x = x, .y = 5, .button = cubeui::LEFT_BUTTON });
}

macro void type(App* app, Key key = (Key)'x', Modifiers mods = { }) {
	app.key({ .kind = KEY_DOWN, .key = key, .mods = mods });
	app.key({ .kind = KEY_UP, .key = key, .mods = mods });
	@settle(app);
}

fn void a_key_press_reaches_the_focused_entity() {
	App app;
	defer app.free();
	FormHandle form = @open(&app);
	Form* f = form.get(&app)!!;

	press(&app, 60);
	type(&app);
	test::eq(f.b.get(&app)!!.keys, 1);
	test::eq(f.a.get(&app)!!.keys, 0);
	test::eq(f.keys, 0);
	test::@check(f.b.get(&app)!!.focused);
}

fn void pressing_outside_focusable_elements_takes_the_focus_away() {
	App app;
	defer app.free();
	FormHandle form = @open(&app);
	Form* f = form.get(&app)!!;

	press(&app, 10);
	@settle(&app);
	test::@check(f.a.get(&app)!!.focused);
	press(&app, 120);
	type(&app);
	test::eq(f.keys, 1); // the root view gets keys again
	test::@check(!f.a.get(&app)!!.focused); // it rendered again when it lost the focus
}

fn void a_released_focused_entity_gives_keys_back_to_the_root_view() {
	App app;
	defer app.free();
	FormHandle form = @open(&app);
	Form* f = form.get(&app)!!;

	press(&app, 10);
	f.a.release(&app)!!;
	type(&app);
	test::eq(f.keys, 1);
}

fn void tab_moves_the_focus_through_focusable_elements_and_wraps() {
	App app;
	defer app.free();
	FormHandle form = @open(&app);
	Form* f = form.get(&app)!!;

	type(&app, TAB);
	test::eq(app.focused_entity(), (int)f.a.index);
	type(&app, TAB);
	test::eq(app.focused_entity(), (int)f.b.index);
	type(&app, TAB);
	test::eq(app.focused_entity(), (int)f.a.index);
	type(&app, TAB, { .shift = true });
	test::eq(app.focused_entity(), (int)f.b.index);
	test::eq(f.keys + f.a.get(&app)!!.keys + f.b.get(&app)!!.keys, 0); // Tab reached no key method
}
