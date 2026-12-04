module cubeui::text_field_test @test;
import cubeui, cubeui::entity, std::time;

alias FieldHandle = entity::Handle{TextField};

macro FieldHandle @open(App* app, String text = "") {
	app.init(mem);
	app.set_time((Duration)0);
	FieldHandle h = entity::create(app, cubeui::text_field(mem, text));
	app.set_focus(h.index, h.generation);
	app.frame();
	return h;
}

macro void type(App* app, String s) {
	app.text({ .kind = TEXT, .text = s });
	app.frame();
}

macro void compose(App* app, String s) {
	app.text({ .kind = COMPOSE, .text = s, .selection_start = -1 });
	app.frame();
}

macro void press(App* app, Key key, Modifiers mods = { }) {
	app.key({ .kind = KEY_DOWN, .key = key, .mods = mods });
	app.key({ .kind = KEY_UP, .key = key, .mods = mods });
	app.frame();
}

fn void typed_text_goes_in_at_the_caret() {
	App app;
	defer app.free();
	FieldHandle h = @open(&app, "あい");

	press(&app, LEFT);
	type(&app, "x");
	press(&app, BACKSPACE);
	press(&app, BACKSPACE);
	type(&app, "ん");
	test::eq(h.get(&app)!!.content(), "んい");
}

fn void a_selection_is_replaced_cut_and_pasted() {
	App app;
	defer app.free();
	FieldHandle h = @open(&app, "hello");
	Modifiers primary = env::DARWIN ? { .cmd = true } : { .ctrl = true };

	press(&app, LEFT, { .shift = true });
	press(&app, LEFT, { .shift = true });
	type(&app, "p!");
	test::eq(h.get(&app)!!.content(), "help!");

	press(&app, (Key)'a', primary);
	press(&app, (Key)'x', primary);
	test::eq(h.get(&app)!!.content(), "");
	app.set_clipboard("one\ntwo");
	press(&app, (Key)'v', primary);
	test::eq(h.get(&app)!!.content(), "one");
}

fn void a_composition_holds_the_keys_until_it_is_committed() {
	App app;
	defer app.free();
	FieldHandle h = @open(&app, "a");

	compose(&app, "か");
	press(&app, BACKSPACE); // the input method's, not the field's
	test::eq(h.get(&app)!!.content(), "a");
	test::eq(h.get(&app)!!.composition.str_view(), "か");
	type(&app, "漢");
	test::eq(h.get(&app)!!.content(), "a漢");
	test::eq(h.get(&app)!!.composition.len(), 0);
}

fn void the_caret_blinks_only_while_the_field_has_the_focus() {
	App app;
	defer app.free();
	FieldHandle h = @open(&app);

	app.set_time(cubeui::CARET_BLINK);
	app.frame();
	test::@check(h.get(&app)!!.caret_hidden);
	app.blur();
	app.frame();
	test::eq(h.get(&app)!!.blink, (TimerId)0);
	test::eq(app.wait_ms(), -1);
}
