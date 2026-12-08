module qbui::kit::text_field_test @test;
import qbui, qbui::kit, qbui::entity, std::time, std::math, std::collections::list;

alias FieldHandle = entity::Handle{kit::TextField};

macro FieldHandle @open(App* app, String text = "") {
	app.init(mem);
	app.set_time((Duration)0);
	FieldHandle h = entity::create(app, kit::text_field(text));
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
	test::eq(h.get(&app)!!.text(), "んい");
}

fn void a_selection_is_replaced_cut_and_pasted() {
	App app;
	defer app.free();
	FieldHandle h = @open(&app, "hello");
	Modifiers primary = env::DARWIN ? { .cmd = true } : { .ctrl = true };

	press(&app, LEFT, { .shift = true });
	press(&app, LEFT, { .shift = true });
	type(&app, "p!");
	test::eq(h.get(&app)!!.text(), "help!");

	press(&app, (Key)'a', primary);
	press(&app, (Key)'x', primary);
	test::eq(h.get(&app)!!.text(), "");
	app.set_clipboard("one\ntwo");
	press(&app, (Key)'v', primary);
	test::eq(h.get(&app)!!.text(), "one");
}

fn void a_composition_holds_the_keys_until_it_is_committed() {
	App app;
	defer app.free();
	FieldHandle h = @open(&app, "a");

	compose(&app, "か");
	press(&app, BACKSPACE); // the input method's, not the field's
	test::eq(h.get(&app)!!.text(), "a");
	test::eq(h.get(&app)!!.composition.str_view(), "か");
	type(&app, "漢");
	test::eq(h.get(&app)!!.text(), "a漢");
	test::eq(h.get(&app)!!.composition.len(), 0);
}

fn void a_composition_keeps_the_part_the_input_method_converts() {
	App app;
	defer app.free();
	FieldHandle h = @open(&app);

	app.text({ .kind = COMPOSE, .text = "かんじ", .selection_start = 3, .selection_length = 3 });
	app.frame();
	test::@check(h.get(&app)!!.composition_target == (sz[2]) { 3, 6 });
	compose(&app, "かんじ");
	test::@check(h.get(&app)!!.composition_target == (sz[2]) { 0, 0 });
}

fn void the_caret_blinks_only_while_the_field_has_the_focus() {
	App app;
	defer app.free();
	FieldHandle h = @open(&app);

	app.set_time(kit::CARET_BLINK);
	app.frame();
	test::@check(h.get(&app)!!.caret_hidden);
	app.blur();
	app.frame();
	test::eq(h.get(&app)!!.blink, (TimerId)0);
	test::eq(app.wait_ms(), -1);
}

fn void option_arrows_move_and_delete_by_word() {
	App app;
	defer app.free();
	FieldHandle h = @open(&app, "one two, three");

	press(&app, LEFT, { .alt = true });
	test::eq(h.get(&app)!!.caret, 9);
	press(&app, LEFT, { .alt = true });
	test::eq(h.get(&app)!!.caret, 4);
	press(&app, RIGHT, { .alt = true, .shift = true });
	test::eq(h.get(&app)!!.selection()[1], 7);
	press(&app, END);
	press(&app, BACKSPACE, { .alt = true });
	test::eq(h.get(&app)!!.text(), "one two, ");
}

fn void typing_undoes_as_one_step_and_redoes() {
	App app;
	defer app.free();
	FieldHandle h = @open(&app, "a");
	Modifiers primary = env::DARWIN ? { .cmd = true } : { .ctrl = true };
	Modifiers primary_shift = primary;
	primary_shift.shift = true;

	type(&app, "b");
	type(&app, "c");
	press(&app, BACKSPACE);
	test::eq(h.get(&app)!!.text(), "ab");
	press(&app, (Key)'z', primary);
	test::eq(h.get(&app)!!.text(), "abc");
	press(&app, (Key)'z', primary);
	test::eq(h.get(&app)!!.text(), "a");
	press(&app, (Key)'z', primary_shift);
	test::eq(h.get(&app)!!.text(), "abc");
	type(&app, "!");
	test::eq(h.get(&app)!!.text(), "abc!");
	test::eq(h.get(&app)!!.redo.len(), 0);
	press(&app, (Key)'z', primary_shift); // a new edit drops what could be redone
	test::eq(h.get(&app)!!.text(), "abc!");
}

fn void deleting_nothing_is_no_undo_step() {
	App app;
	defer app.free();
	FieldHandle h = @open(&app, "a");
	Modifiers primary = env::DARWIN ? { .cmd = true } : { .ctrl = true };

	type(&app, "b");
	press(&app, (Key)'z', primary);
	press(&app, HOME);
	press(&app, BACKSPACE);
	test::eq(h.get(&app)!!.undo.len(), 0);
	test::eq(h.get(&app)!!.redo.len(), 1);
}

const String NOTO = "../../test/fonts/NotoSansJP.ttf";

// A field 300 wide at the top-left of the window, laid out so presses find it.
macro FieldHandle @open_laid_out(App* app, String text) {
	FieldHandle h = @open(app, text);
	app.load_font(NOTO)!!;
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 300, 40, &app.fonts);
	};
	return h;
}

// Logical x of the boundary before character `n` of full-width text: padding, then one em each.
macro float before_char(int n) => 4 + 13.0f * n;

// Send a pointer event, then render and lay out again, as a window's draw would.
macro void pointer(
	App* app,
	EventKind kind,
	float x,
	uint clicks = 1,
	Modifiers mods = { },
	uint button = qbui::LEFT_BUTTON
) {
	app.pointer({ .kind = kind, .x = x, .y = 10, .button = button, .clicks = clicks, .mods = mods });
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 300, 40, &app.fonts);
	};
}

fn void a_word_drag_keeps_to_character_starts_after_the_text_shrank() {
	App app;
	defer app.free();
	FieldHandle h = @open_laid_out(&app, "ab \u3042\u3044\u3046");
	pointer(&app, POINTER_DOWN, before_char(0) + 1, clicks: 2);
	press(&app, BACKSPACE);
	kit::TextField* f = h.get(&app)!!;
	test::eq(f.text(), " \u3042\u3044\u3046");

	// the word's end, 2, is now inside the first full-width character
	pointer(&app, POINTER_MOVE, before_char(0) + 1);
	String s = f.text();
	foreach (at : (sz[]) { f.anchor, f.caret }) {
		test::@check(at == s.len || !conv::is_cont(s[at]), "offset %d inside a character", at);
	}
}

fn void a_press_places_the_caret_and_a_drag_selects() {
	App app;
	defer app.free();
	FieldHandle h = @open_laid_out(&app, "日本語です");

	pointer(&app, POINTER_DOWN, before_char(2) + 3);
	test::eq(h.get(&app)!!.caret, 6);
	pointer(&app, POINTER_MOVE, before_char(4) - 3);
	pointer(&app, POINTER_UP, before_char(4) - 3);
	test::eq(h.get(&app)!!.selection()[0], 6);
	test::eq(h.get(&app)!!.selection()[1], 12);
	pointer(&app, POINTER_DOWN, before_char(1), mods: { .shift = true });
	test::eq(h.get(&app)!!.selection()[0], 3);
	test::eq(h.get(&app)!!.selection()[1], 6);
}

fn void a_double_press_selects_a_word_and_a_triple_press_everything() {
	App app;
	defer app.free();
	FieldHandle h = @open_laid_out(&app, "日本 語です");

	pointer(&app, POINTER_DOWN, before_char(0) + 4, clicks: 2);
	test::eq(h.get(&app)!!.selection()[0], 0);
	test::eq(h.get(&app)!!.selection()[1], 6);
	pointer(&app, POINTER_UP, before_char(0) + 4, clicks: 2);
	pointer(&app, POINTER_DOWN, before_char(0) + 4, clicks: 3);
	test::eq(h.get(&app)!!.selection()[1], h.get(&app)!!.text().len);
	pointer(&app, POINTER_MOVE, before_char(0) + 5); // a jitter keeps what the presses selected
	test::eq(h.get(&app)!!.selection()[0], 0);
	test::eq(h.get(&app)!!.selection()[1], h.get(&app)!!.text().len);
}

fn void a_drag_after_a_double_press_extends_by_words() {
	App app;
	defer app.free();
	FieldHandle h = @open_laid_out(&app, "日本 語です");

	pointer(&app, POINTER_DOWN, before_char(0) + 4, clicks: 2);
	pointer(&app, POINTER_MOVE, 250);
	test::eq(h.get(&app)!!.selection()[0], 0);
	test::eq(h.get(&app)!!.selection()[1], h.get(&app)!!.text().len);
	pointer(&app, POINTER_MOVE, before_char(1));
	pointer(&app, POINTER_UP, before_char(1));
	test::eq(h.get(&app)!!.selection()[1], 6); // back to the first word
}

fn void long_text_scrolls_to_keep_the_caret_in_view() {
	App app;
	defer app.free();
	// forty characters of 13 px: 520 px in a 300 px field
	FieldHandle h = @open_laid_out(
		&app,
		"あいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほまみむめもやゆよらり"
	);
	kit::TextField* f = h.get(&app)!!;

	press(&app, END);
	@pool() {
		qbui::layout(app.root_tree(), 300, 40, &app.fonts);
	};
	app.entities.slots[h.index].dirty = true; // the view's width is known now
	app.frame();
	test::gt(f.offset, 200f);
	test::lt(f.offset, 260f);
	@pool() {
		qbui::layout(app.root_tree(), 300, 40, &app.fonts);
	};
	pointer(&app, POINTER_DOWN, 5); // a press at the left edge lands where the scrolled text shows
	test::gt(f.caret, (sz)3 * 15);
	pointer(&app, POINTER_UP, 5);
	press(&app, HOME);
	test::eq(f.offset, 0f);
}

fn void a_right_button_drag_selects_nothing_and_ends_no_left_drag() {
	App app;
	defer app.free();
	FieldHandle h = @open_laid_out(&app, "日本語です");

	pointer(&app, POINTER_DOWN, before_char(4), button: 3);
	pointer(&app, POINTER_MOVE, before_char(1));
	pointer(&app, POINTER_UP, before_char(1), button: 3);
	test::eq(h.get(&app)!!.selection()[1] - h.get(&app)!!.selection()[0], 0);

	pointer(&app, POINTER_DOWN, before_char(1));
	pointer(&app, POINTER_DOWN, before_char(2), button: 3);
	pointer(&app, POINTER_UP, before_char(2), button: 3);
	pointer(&app, POINTER_MOVE, before_char(3)); // the left button is still down
	test::eq(h.get(&app)!!.selection()[0], 3);
	test::eq(h.get(&app)!!.selection()[1], 9);
}

struct Holder {
	FieldHandle field;
}

fn void Holder.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN, .p = 20 }) {
		cx.view(self.field);
	};
}

fn void a_press_in_a_placed_field_counts_from_the_field() {
	App app;
	defer app.free();
	FieldHandle h = @open_laid_out(&app, "日本語です");
	entity::Handle{Holder} holder = entity::create(&app, (Holder) { .field = h });
	app.set_root(holder);
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 300, 80, &app.fonts);
	};

	app.pointer(
		{ .kind = POINTER_DOWN, .x = 20 + before_char(2) + 3, .y = 30, .button = qbui::LEFT_BUTTON, .clicks = 1 }
	);
	app.frame();
	test::eq(h.get(&app)!!.caret, 6);
}

// The x of every glyph of the field, in drawing order.
macro float[] glyph_xs(App* app) {
	app.frame();
	List{Quad} quads;
	quads.tinit();
	Element* root = app.root_tree();
	qbui::layout(root, 300, 40, &app.fonts);
	qbui::draw_list(root, &quads, null, &app.fonts, 2);
	List{float} xs;
	xs.tinit();
	foreach (q : quads) if (q.params[3] == 1 && q.uv[2] > 0) xs.push(q.bounds[0]);
	return xs.array_view();
}

fn void moving_the_caret_and_selecting_do_not_move_the_characters() {
	App app;
	defer app.free();
	FieldHandle h = @open_laid_out(&app, "AVAWAYa");

	@pool() {
		float[] still = glyph_xs(&app);
		foreach (at : (sz[]) { 1, 2, 5 }) {
			h.get(&app)!!.caret = at;
			h.get(&app)!!.anchor = 1;
			app.entities.slots[h.index].dirty = true;
			float[] moved = glyph_xs(&app);
			test::eq(moved.len, still.len);
			foreach (i, x : still) test::@check(
				math::abs(moved[i] - x) < 0.01,
				"glyph %d moved from %f to %f",
				i,
				x,
				moved[i]
			);
		}
	};
}

fn void a_press_counts_from_the_padding_and_border_of_a_box_of_its_own() {
	App app;
	defer app.free();
	FieldHandle h = @open(&app, "日本語です");
	app.load_font(NOTO)!!;
	h.get(&app)!!.look = { .own_box = true, .box = { .h = 26, .px = 16, .border = 2 } };
	h.notify(&app);
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 300, 40, &app.fonts);
	};

	pointer(&app, POINTER_DOWN, 18 + 13.0f * 2 + 3);
	test::eq(h.get(&app)!!.caret, 6);
}

fn void an_empty_commit_ends_a_composition_and_keeps_the_selection() {
	App app;
	defer app.free();
	FieldHandle h = @open(&app, "hello");

	press(&app, LEFT, { .shift = true });
	compose(&app, "か");
	app.text({ .kind = TEXT, .text = "" }); // the input method gave the composition up
	app.frame();
	kit::TextField* f = h.get(&app)!!;
	test::eq(f.text(), "hello");
	test::eq(f.composition.len(), 0);
}

fn void text_actions_are_found_by_their_name_in_any_case() {
	test::@check(kit::text_action_named("delete_word_left")!! == kit::TextAction.DELETE_WORD_LEFT);
	test::@check(kit::text_action_named("SELECT_ALL")!! == kit::TextAction.SELECT_ALL);
	test::@check(kit::text_action_named("complete")!! == kit::TextAction.COMPLETE);
	test::@check(@catch(kit::text_action_named("fly")) == NOT_FOUND);
}
