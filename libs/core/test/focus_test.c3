module qbui::focus_test @test;
import qbui, qbui::entity, qbui::stub;

struct Field {
	int keys;
	bool focused; // has_focus, as the last render saw it
	bool passes; // hands every key on up the tree
}

fn void Field.render(&self, Cx* cx) {
	self.focused = cx.has_focus();
	cx.@div({ .w = 50, .h = 20, .focusable = true }, cx.on_key_down(&Field.pressed)) {
	};
}

fn void Field.pressed(&self, Cx* cx, KeyEvent event) {
	self.keys++;
	if (self.passes) cx.propagate();
}

alias FieldHandle = entity::Handle{Field};

struct Form {
	FieldHandle a, b;
	int keys;
	int saves;
}

fn void Form.pressed(&self, Cx* cx, KeyEvent event) => self.keys++;

fn void Form.save(&self, Cx* cx) => self.saves++;

// field a covers x 0..50, field b 50..100, and a plain box 100..150
fn void Form.render(&self, Cx* cx) {
	cx.@div({ .align = START }, cx.on_key("primary+s", &Form.save), cx.on_key_down(&Form.pressed)) {
		cx.view(self.a);
		cx.view(self.b);
		cx.box({ .w = 50, .h = 20 });
	};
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
		qbui::layout(app.root_tree(), 200, 100, tmem);
	};
}

macro void press(App* app, float x) {
	app.pointer({ .kind = POINTER_DOWN, .x = x, .y = 5, .button = qbui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_UP, .x = x, .y = 5, .button = qbui::LEFT_BUTTON });
}

macro void type(App* app, Key key = (Key)'x', Modifiers mods = { }) {
	app.key({ .kind = KEY_DOWN, .key = key, .mods = mods });
	app.key({ .kind = KEY_UP, .key = key, .mods = mods });
	@settle(app);
}

fn void a_key_press_reaches_the_focused_element_and_stops_there() {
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

fn void a_handler_that_propagates_passes_the_key_up() {
	App app;
	defer app.free();
	FormHandle form = @open(&app);
	Form* f = form.get(&app)!!;
	f.a.get(&app)!!.passes = true;

	press(&app, 10);
	type(&app);
	test::eq(f.a.get(&app)!!.keys, 1);
	test::eq(f.keys, 1);
}

fn void a_chord_handler_up_the_tree_takes_its_chord() {
	App app;
	defer app.free();
	FormHandle form = @open(&app);
	Form* f = form.get(&app)!!;
	f.a.get(&app)!!.passes = true;
	Modifiers primary = env::DARWIN ? (Modifiers) { .cmd = true } : (Modifiers) { .ctrl = true };

	press(&app, 10);
	type(&app, (Key)'s', primary);
	test::eq(f.saves, 1);
	test::eq(f.keys, 0); // the chord came first at the form and did not pass the key on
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
	test::eq(f.keys, 1); // the root element gets keys again
	test::@check(!f.a.get(&app)!!.focused); // it rendered again when it lost the focus
}

fn void a_released_focused_entity_gives_keys_back_to_the_root_element() {
	App app;
	defer app.free();
	FormHandle form = @open(&app);
	Form* f = form.get(&app)!!;

	press(&app, 10);
	f.a.release(&app)!!;
	@settle(&app);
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
	test::eq(f.keys + f.a.get(&app)!!.keys + f.b.get(&app)!!.keys, 0); // Tab reached no key handler
}

// Two fields in one entity, told apart by the focus.
struct Twin {
	int[2] keys;
	int[2] focuses;
	int[2] blurs;
	int[2] releases;
	String[2] typed;
}

fn void Twin.pressed(&self, Cx* cx, int field, KeyEvent event) => self.keys[field]++;

fn void Twin.released(&self, Cx* cx, int field, KeyEvent event) => self.releases[field]++;

fn void Twin.typed_text(&self, Cx* cx, int field, TextEvent event) => self.typed[field] = event.text.copy(mem);

fn void Twin.focused(&self, Cx* cx, int field) => self.focuses[field]++;

fn void Twin.blurred(&self, Cx* cx, int field) => self.blurs[field]++;

fn void Twin.render(&self, Cx* cx) {
	cx.@div({ .align = START }) {
		for (int i = 0; i < 2; i++) {
			cx.box(
				{ .w = 50, .h = 20, .focusable = true },
				cx.on_key_down(&Twin.pressed, i),
				cx.on_key_up(&Twin.released, i),
				cx.on_text(&Twin.typed_text, i),
				cx.on_focus(&Twin.focused, i),
				cx.on_blur(&Twin.blurred, i)
			);
		}
	};
}

fn void tab_moves_between_two_elements_of_one_entity_with_focus_and_blur() {
	App app;
	defer app.free();
	app.init(mem);
	entity::Handle{Twin} h = entity::create(&app, { });
	@settle(&app);
	Twin* p = h.get(&app)!!;

	type(&app, TAB);
	type(&app);
	type(&app, TAB);
	type(&app);
	type(&app);
	test::eq(p.keys[0], 1);
	test::eq(p.keys[1], 2);
	test::eq(p.focuses[0], 1);
	test::eq(p.focuses[1], 1);
	test::eq(p.blurs[0], 1);
	test::eq(p.blurs[1], 0);
}

fn void key_releases_and_text_reach_the_focused_element_of_an_entity() {
	App app;
	defer app.free();
	app.init(mem);
	entity::Handle{Twin} h = entity::create(&app, { });
	@settle(&app);
	Twin* p = h.get(&app)!!;
	defer for (int i = 0; i < 2; i++) p.typed[i].free(mem);

	type(&app, TAB);
	type(&app, TAB);
	int[2] before = p.releases;
	type(&app);
	app.text({ .kind = TEXT, .text = "é" });
	@settle(&app);
	test::eq(p.releases[0], before[0]);
	test::eq(p.releases[1], before[1] + 1);
	test::eq(p.typed[0], "");
	test::eq(p.typed[1], "é");
}

fn void a_stale_handle_leaves_the_focus_where_it_is() {
	App app;
	defer app.free();
	FormHandle form = @open(&app);
	Form* f = form.get(&app)!!;
	FieldHandle old_a = f.a;

	press(&app, 60); // field b
	f.a.release(&app)!!;
	f.a = entity::create(&app, (Field) { }); // takes the slot of the old field a
	@settle(&app);
	app.set_focus(old_a.index, old_a.generation);
	@settle(&app);
	test::@check(f.b.get(&app)!!.focused);
	test::@check(!f.a.get(&app)!!.focused);
}

fn void an_entity_keeps_the_focus_while_another_window_is_current() {
	App app;
	defer app.free();
	FormHandle form = @open(&app);
	Form* f = form.get(&app)!!;

	press(&app, 10);
	Stub one = { .number = 1 };
	Stub two = { .number = 2 };
	app.add_window(&one, form.index, form.generation); // the window the form was already shown in
	FieldHandle lone = entity::create(&app, (Field) { });
	app.window = app.add_window(&two, lone.index, lone.generation);
	f.a.notify(&app)!!;
	app.frame();
	test::@check(f.a.get(&app)!!.focused);
}

struct Silent {
	int unused;
}

fn void Silent.render(&self, Cx* cx) {
	cx.@div({ .focusable = true, .w = 10, .h = 10 }, cx.key_sends("enter", (On) { })) {
	};
}

fn void a_key_bound_to_no_message_does_nothing() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Silent} h = entity::create(&app, { });
	@settle(&app);
	app.set_focus(h.index, h.generation);
	app.key({ .kind = KEY_DOWN, .key = ENTER });
	app.frame();
	test::eq(app.messages.len(), 0);
}

fn void focus_queries_name_the_entity_of_a_handle() {
	App app;
	defer app.free();
	FormHandle form = @open(&app);
	FieldHandle a = form.get(&app)!!.a;
	FieldHandle b = form.get(&app)!!.b;
	Cx cx = { .app = &app, .entity = form.index };

	app.focus(b);
	test::@check(app.focused(b) && cx.focused(b) && b.focused(&app));
	test::@check(!app.focused(a));
	a.focus(&cx);
	test::@check(a.focused(&app) && !b.focused(&app));
	app.blur();
	test::@check(!a.focused(&app));
}
