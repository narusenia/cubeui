module qbui::kit::editor_test;
import qbui, qbui::kit, qbui::entity, flex, rope, std::time, std::os::env, std::math, std::collections::list;

alias EditorHandle = entity::Handle{kit::Editor};

const String NOTO = "../../test/fonts/NotoSansJP.ttf";

macro EditorHandle @open(App* app, String text) {
	app.init(mem);
	app.load_font(NOTO)!!;
	app.set_time((Duration)0);
	EditorHandle h = entity::create(app, kit::editor(text));
	app.set_focus(h.index, h.generation);
	@step(app);
	return h;
}

macro void @step(App* app) {
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 400, 300, &app.fonts);
	};
}

macro void press(App* app, Key key, Modifiers mods = { }) {
	app.key({ .kind = KEY_DOWN, .key = key, .mods = mods });
	app.key({ .kind = KEY_UP, .key = key, .mods = mods });
	@step(app);
}

macro void type(App* app, String s) {
	app.text({ .kind = TEXT, .text = s });
	@step(app);
}

macro void @expect(App* app, EditorHandle h, String text) {
	@pool() {
		test::eq(h.get(app)!!.text(tmem), text);
	};
}

// Adds a caret on the next line, with the chord of the platform.
macro void add_caret_below(App* app) {
	$if env::DARWIN:
		press(app, DOWN, { .cmd = true, .alt = true });
	$else
		press(app, DOWN, { .ctrl = true, .alt = true });
	$endif
}

// The first popup in the tree under `e`.
fn Element* find_popup(Element* e) {
	if (e.popup) return e;
	for (Element* c = e.first_child; c; c = c.next) {
		Element* found = find_popup(c);
		if (found) return found;
	}
	return null;
}

fn kit::TextLook look_from(
	Theme* theme
) => { .own_box = true, .box = { .bg = theme.background }, .caret = theme.primary };

// Row `i` of a completion popup, when it is in view; else null.
fn Element* completion_row(Element* popup, sz i) {
	for (Element* c = popup.first_child.first_child; c; c = c.next) if (c.style.key
		== (ulong)i + 1) return c.first_child;
	return null;
}

// The first element under `e` that shows `text`, or null.
fn Element* find_text(Element* e, String text) {
	if (e.text == text) return e;
	for (Element* c = e.first_child; c; c = c.next) {
		Element* found = find_text(c, text);
		if (found) return found;
	}
	return null;
}

// How many overlay boxes, such as carets and whitespace marks, are under `e`.
fn int count_overlays(Element* e) {
	int n = e.style.overlay ? 1 : 0;
	for (Element* c = e.first_child; c; c = c.next) n += count_overlays(c);
	return n;
}

// The overlays drawn on " a  b c " with `marks`, the first four bytes selected.
fn int overlays_with(kit::WhitespaceMarks marks) {
	App app;
	defer app.free();
	EditorHandle h = @open(&app, " a  b c ");
	h.@change(&app ; kit::Editor* e) {
		e.select(0, 4);
		e.show_whitespace = marks;
	};
	@step(&app);
	return count_overlays(app.root_tree());
}

// Whether an element under `e` shows `text`.
fn bool shows_text(Element* e, String text) {
	if (e.text == text) return true;
	for (Element* c = e.first_child; c; c = c.next) {
		if (shows_text(c, text)) return true;
	}
	return false;
}


// What a highlighter was asked: the rows, and the line it got for row 0.
struct Asked {
	kit::Editor* editor; // the editor the highlighter was given
	int rows;
	sz last_row;
	char[16] first;
	sz first_len;
}

// Marks the second line, and counts the rows it was asked for.
fn void mark_second(void* data, Cx* cx, sz row) {
	((Asked*)data).rows++;
	if (row == 1) cx.text("E");
}

// Colors each line as one run, and notes what it was asked.
fn void color_all(void* data, kit::Editor* editor, Theme* theme, sz row, String line, List{TextRun}* runs) {
	Asked* asked = data;
	asked.editor = editor;
	asked.rows++;
	asked.last_row = row;
	if (row == 0) {
		asked.first_len = math::min(line.len, (sz)16);
		asked.first[:asked.first_len] = line[:asked.first_len];
	}
	runs.push({ .start = 0, .end = line.len, .color = theme.primary });
}


// An app that answers an editor's completion requests.
struct Asker {
	EditorHandle editor;
	int asked;
}

fn void Asker.ask(&self, Cx* cx) => self.asked++;

fn void Asker.render(&self, Cx* cx) {
	self.editor.on_completion_asked(cx, cx.handler(&Asker.ask));
	cx.view(self.editor);
}


// An app that answers where the pointer rests in an editor with the byte it is at.
struct Hoverer {
	EditorHandle editor;
	int asked;
}

fn void Hoverer.ask(&self, Cx* cx) {
	self.asked++;
	kit::Editor* e = self.editor.get(cx)!!;
	if (e.hover_at == 7) {
		e.show_hover("fn void world()", { { .start = 0, .end = 2, .underline = true } }); // as an app marks code
	} else {
		e.show_hover("other");
	}
	self.editor.notify(cx);
}

fn void Hoverer.render(&self, Cx* cx) {
	self.editor.on_hover_asked(cx, cx.handler(&Hoverer.ask));
	cx.view(self.editor);
}

// An app with its own use for Escape, such as closing a find bar.
struct Escaper {
	EditorHandle editor;
	int escapes;
}

fn void Escaper.escape(&self, Cx* cx) => self.escapes++;

fn void Escaper.render(&self, Cx* cx) {
	cx.@div({ }, cx.on_key("escape", &Escaper.escape)) {
		cx.view(self.editor);
	};
}

fn void count_changes(void* data, rope::Buffer* buffer, rope::Change change) => (*(int*)data)++;

module qbui::kit::editor_test @test;
import qbui, qbui::kit, qbui::entity, qbui::keymap, flex, rope, std::time, std::os::env;

fn void a_keymap_gets_the_editors_default_keys() {
	kit::Editor e = kit::editor();
	defer e.free();
	keymap::Keymap{kit::TextAction} keys;
	keys.init(mem);
	defer keys.free();

	kit::bind_editor_keys(&keys);
	test::eq(keys.bindings.len(), e.keymap.bindings.len());
	test::eq(keys.lookup({ .key = LEFT, .down = true })!!, kit::TextAction.LEFT);
}

fn void typing_goes_in_at_every_caret_and_undoes_at_once() {
	App app;
	defer app.free();
	EditorHandle h = @open(&app, "ab\ncd\nef");

	add_caret_below(&app);
	add_caret_below(&app);
	test::eq(h.get(&app)!!.selections.len(), 3);
	type(&app, "x");
	type(&app, "y");
	@expect(&app, h, "xyab\nxycd\nxyef");

	press(&app, (Key)'z', { .cmd = env::DARWIN, .ctrl = !env::DARWIN });
	@expect(&app, h, "ab\ncd\nef");
	test::eq(h.get(&app)!!.selections.len(), 3);
	press(&app, (Key)'z', { .cmd = env::DARWIN, .ctrl = !env::DARWIN, .shift = true });
	@expect(&app, h, "xyab\nxycd\nxyef");
}

fn void up_and_down_keep_the_column_and_stop_at_short_lines() {
	App app;
	defer app.free();
	EditorHandle h = @open(&app, "abcd\nx\nabcd");

	press(&app, RIGHT);
	press(&app, RIGHT);
	press(&app, RIGHT);
	press(&app, DOWN);
	test::eq(h.get(&app)!!.selections[0].caret, 6); // the end of "x"
	press(&app, DOWN);
	test::eq(h.get(&app)!!.selections[0].caret, 8); // one character into the last line
	press(&app, UP);
	press(&app, UP);
	test::eq(h.get(&app)!!.selections[0].caret, 1);
}

fn void up_and_down_move_by_the_rows_of_a_wrapped_line() {
	App app;
	defer app.free();
	DString words;
	words.init(mem);
	defer words.free();
	for (int i = 0; i < 40; i++) words.append("word ");
	words.append("\nshort");
	EditorHandle h = @open(&app, words.str_view());
	app.entities.slots[h.index].dirty = true;
	@step(&app);

	press(&app, DOWN);
	sz caret = h.get(&app)!!.selections[0].caret;
	test::gt(caret, 0); // the second row of the long line, not the next line
	test::lt(caret, 200);
	press(&app, UP);
	test::eq(h.get(&app)!!.selections[0].caret, 0);
	press(&app, END);
	press(&app, DOWN);
	test::eq(h.get(&app)!!.selections[0].caret, 206); // the end of "short"
}

fn void a_composition_shows_at_the_caret_until_it_is_committed() {
	App app;
	defer app.free();
	EditorHandle h = @open(&app, "ab\ncd");

	press(&app, RIGHT);
	app.text({ .kind = COMPOSE, .text = "かな", .selection_start = -1 });
	@step(&app);
	kit::Editor* e = h.get(&app)!!;
	test::eq(e.composition.str_view(), "かな");
	press(&app, BACKSPACE); // the input method's, not the editor's
	@expect(&app, h, "ab\ncd");
	test::@check(shows_text(app.root_tree(), "aかなb"));
	type(&app, "仮名");
	@expect(&app, h, "a仮名b\ncd");
	test::eq(e.composition.len(), 0);
}

fn void a_drag_resting_below_the_editor_scrolls_on() {
	App app;
	defer app.free();
	DString lines;
	lines.init(mem);
	defer lines.free();
	for (int i = 0; i < 100; i++) lines.appendf("line %d\n", i);
	EditorHandle h = @open(&app, lines.str_view());
	@step(&app);
	kit::Editor* e = h.get(&app)!!;

	float x = e.text_left + 1;
	app.pointer({ .kind = POINTER_DOWN, .x = x, .y = 5, .button = qbui::LEFT_BUTTON, .clicks = 1 });
	app.pointer({ .kind = POINTER_MOVE, .x = x, .y = 320, .button = qbui::LEFT_BUTTON });
	@step(&app);
	float first = e.scroll.y;
	for (int i = 1; i <= 5; i++) {
		app.set_time(qbui::ms(16) * i);
		@step(&app);
	}
	test::gt(e.scroll.y, first); // with no further move
	app.pointer({ .kind = POINTER_UP, .x = x, .y = 320, .button = qbui::LEFT_BUTTON });
	@step(&app);
	test::eq(e.drag_timer, (TimerId)0);
}

fn void backspace_deletes_at_every_caret_and_joins_lines() {
	App app;
	defer app.free();
	EditorHandle h = @open(&app, "ab\ncd");

	press(&app, END);
	add_caret_below(&app);
	press(&app, BACKSPACE);
	@expect(&app, h, "a\nc");
	press(&app, HOME);
	press(&app, BACKSPACE);
	@expect(&app, h, "ac");
	// the caret at the start had nothing to delete
	test::eq(h.get(&app)!!.selections[0].caret, 0);
	test::eq(h.get(&app)!!.selections[1].caret, 1);
}

fn void a_selection_across_lines_is_replaced_by_enter() {
	App app;
	defer app.free();
	EditorHandle h = @open(&app, "one\ntwo");

	press(&app, RIGHT);
	press(&app, DOWN, { .shift = true });
	press(&app, ENTER);
	@expect(&app, h, "o\nwo");
	test::eq(h.get(&app)!!.buffer.text.line_count(), 2);
}

fn void a_press_places_the_caret_on_the_line_under_it() {
	App app;
	defer app.free();
	EditorHandle h = @open(&app, "first\nsecond\nthird");
	kit::Editor* e = h.get(&app)!!;

	float y = e.row_height * 1.5f;
	app.pointer({ .kind = POINTER_DOWN, .x = 390, .y = y, .button = qbui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_UP, .x = 390, .y = y, .button = qbui::LEFT_BUTTON });
	@step(&app);
	test::eq(e.selections[0].caret, 12); // the end of "second"
	test::eq(e.selections.len(), 1);
}

fn void a_long_line_wraps_and_a_press_finds_its_second_row() {
	App app;
	defer app.free();
	DString words;
	words.init(mem);
	defer words.free();
	for (int i = 0; i < 40; i++) words.append("word ");
	words.append("\nshort");
	EditorHandle h = @open(&app, words.str_view());
	// the first layout told the editor its width; a window renders it again then
	app.entities.slots[h.index].dirty = true;
	@step(&app);
	kit::Editor* e = h.get(&app)!!;

	test::gt(e.rows.height(0), e.row_height * 1.5f);
	test::eq(e.rows.height(1), e.row_height);
	float y = e.row_height * 1.5f;
	app.pointer({ .kind = POINTER_DOWN, .x = e.text_left, .y = y, .button = qbui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_UP, .x = e.text_left, .y = y, .button = qbui::LEFT_BUTTON });
	@step(&app);
	sz caret = e.selections[0].caret;
	test::gt(caret, 0);
	test::lt(caret, 200);
	test::eq(caret % 5, 0); // at the start of a word, where the row begins
}

fn void setting_the_text_starts_over_saved_with_no_history() {
	App app;
	EditorHandle h = @open(&app, "abc");
	defer app.free();
	kit::Editor* e = h.get(&app)!!;
	type(&app, "x");
	test::@check(e.modified());

	e.set_text("new\nfile");
	test::@check(!e.modified());
	@step(&app);
	@expect(&app, h, "new\nfile");
	$if env::DARWIN:
		press(&app, (Key)'z', { .cmd = true });
	$else
		press(&app, (Key)'z', { .ctrl = true });
	$endif
	@expect(&app, h, "new\nfile"); // nothing to undo
	type(&app, "y");
	@expect(&app, h, "ynew\nfile");
	e.mark_saved();
	test::@check(!e.modified());
}

fn void completion_lists_the_words_that_start_as_the_word_before_the_caret() {
	App app;
	EditorHandle h = @open(&app, "alpha alphabet beta al");
	defer app.free();
	kit::Editor* e = h.get(&app)!!;
	press(&app, END);
	press(&app, SPACE, { .ctrl = true });
	test::@check(e.completing);
	test::eq(e.matches.len(), 2);
	test::eq(e.matches[0].label, "alpha");
	press(&app, DOWN);
	press(&app, ENTER);
	test::@check(!e.completing);
	@expect(&app, h, "alpha alphabet beta alphabet");
	press(&app, BACKSPACE);
	press(&app, SPACE, { .ctrl = true });
	test::eq(e.matches.len(), 1); // only alphabet starts with alphabe
	press(&app, ESCAPE);
	test::@check(!e.completing);
}

fn void the_completion_list_flips_above_the_caret_near_the_bottom() {
	App app;
	EditorHandle h = @open(&app, "alpha alps\n\n\n\n\n\n\n\n\n\n\n\n\nal");
	defer app.free();
	h.get(&app)!!.wrap = false;
	@step(&app);
	for (int i = 0; i < 14; i++) press(&app, DOWN);
	press(&app, END);
	press(&app, SPACE, { .ctrl = true });
	Element* popup = find_popup(app.root_tree());
	test::@check(popup != null);
	Element* caret = popup.parent;
	test::@check(popup.rect.y + popup.rect.h <= caret.rect.y, "above the caret: %s over %s", popup.rect, caret.rect);
}

fn void words_move_and_delete_by_the_option_or_control_key() {
	App app;
	defer app.free();
	EditorHandle h = @open(&app, "let foo = bar.baz;");
	kit::Editor* e = h.get(&app)!!;

	press(&app, END);
	press(&app, LEFT, { .alt = true });
	test::eq(e.selections[0].caret, 14); // before "baz"
	press(&app, LEFT, { .ctrl = true });
	test::eq(e.selections[0].caret, 10); // before "bar", past ". "
	press(&app, RIGHT, { .alt = true, .shift = true });
	test::eq(e.selections[0].caret, 13);
	test::eq(e.selections[0].anchor, 10);
	press(&app, END);
	press(&app, BACKSPACE, { .alt = true });
	@expect(&app, h, "let foo = bar."); // the word and the punctuation after it
}

fn void a_paste_puts_one_line_at_each_caret_when_the_counts_match() {
	App app;
	defer app.free();
	EditorHandle h = @open(&app, "a\nb\nc");
	add_caret_below(&app);
	add_caret_below(&app);
	press(&app, END);
	app.set_clipboard("1\n2\n3\n");
	press(&app, (Key)'v', { .cmd = env::DARWIN, .ctrl = !env::DARWIN });
	@expect(&app, h, "a1\nb2\nc3");
	app.set_clipboard("x\ny");
	press(&app, (Key)'v', { .cmd = env::DARWIN, .ctrl = !env::DARWIN });
	@expect(&app, h, "a1x\ny\nb2x\ny\nc3x\ny");
}

fn void dragging_selects_and_a_double_press_selects_a_word() {
	App app;
	defer app.free();
	EditorHandle h = @open(&app, "first\nsecond word\nthird");
	kit::Editor* e = h.get(&app)!!;

	float x0 = e.text_left + 1;
	float y1 = e.row_height * 1.5f;
	app.pointer({ .kind = POINTER_DOWN, .x = x0, .y = e.row_height * 0.5f, .button = qbui::LEFT_BUTTON, .clicks = 1 });
	app.pointer({ .kind = POINTER_MOVE, .x = 390, .y = y1, .button = qbui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_UP, .x = 390, .y = y1, .button = qbui::LEFT_BUTTON });
	@step(&app);
	test::eq(e.selections[0].anchor, 0);
	test::eq(e.selections[0].caret, 17); // the end of "second word"

	app.pointer({ .kind = POINTER_DOWN, .x = x0, .y = y1, .button = qbui::LEFT_BUTTON, .clicks = 2 });
	app.pointer({ .kind = POINTER_UP, .x = x0, .y = y1, .button = qbui::LEFT_BUTTON });
	@step(&app);
	test::eq(e.selections[0].anchor, 6);
	test::eq(e.selections[0].caret, 12); // "second"

	// a drag after a double press goes by whole words, either way from the first
	app.pointer({ .kind = POINTER_DOWN, .x = x0, .y = y1, .button = qbui::LEFT_BUTTON, .clicks = 2 });
	app.pointer({ .kind = POINTER_MOVE, .x = 390, .y = y1, .button = qbui::LEFT_BUTTON });
	@step(&app);
	test::eq(e.selections[0].anchor, 6);
	test::eq(e.selections[0].caret, 17);
	app.pointer({ .kind = POINTER_MOVE, .x = x0 + 1, .y = e.row_height * 0.5f, .button = qbui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_UP, .x = x0 + 1, .y = e.row_height * 0.5f, .button = qbui::LEFT_BUTTON });
	@step(&app);
	test::eq(e.selections[0].anchor, 12);
	test::eq(e.selections[0].caret, 0); // back to the start of "first"
}

macro void undo_or_redo(App* app, bool redo) {
	$if env::DARWIN:
		press(app, (Key)'z', { .cmd = true, .shift = redo });
	$else
		press(app, (Key)'z', { .ctrl = true, .shift = redo });
	$endif
}

fn void a_delete_that_changes_nothing_keeps_the_redo() {
	App app;
	defer app.free();
	EditorHandle h = @open(&app, "abcdef");
	press(&app, (Key)'a', { .cmd = env::DARWIN, .ctrl = !env::DARWIN });
	press(&app, BACKSPACE);
	undo_or_redo(&app, false);
	@expect(&app, h, "abcdef");
	press(&app, END);
	press(&app, DELETE); // nothing after the caret
	undo_or_redo(&app, true);
	@expect(&app, h, "");
	test::eq(h.get(&app)!!.selections[0].caret, 0);
}

fn void carets_whose_words_overlap_delete_them_once() {
	App app;
	defer app.free();
	EditorHandle h = @open(&app, "hello world");
	kit::Editor* e = h.get(&app)!!;
	e.set_caret(2);
	e.add_caret(4);
	press(&app, BACKSPACE, { .alt = true });
	@expect(&app, h, "o world");
}

fn void a_press_past_a_composition_lands_in_the_text() {
	App app;
	defer app.free();
	EditorHandle h = @open(&app, "ab");
	kit::Editor* e = h.get(&app)!!;
	press(&app, RIGHT);
	app.text({ .kind = COMPOSE, .text = "かな", .selection_start = -1 });
	@step(&app);
	app.pointer({ .kind = POINTER_DOWN, .x = 390, .y = e.row_height * 0.5f, .button = qbui::LEFT_BUTTON, .clicks = 1 });
	app.pointer({ .kind = POINTER_UP, .x = 390, .y = e.row_height * 0.5f, .button = qbui::LEFT_BUTTON });
	@step(&app);
	test::eq(e.selections[0].caret, 2);
}

fn void the_completion_list_takes_a_look_of_its_own() {
	App app;
	defer app.free();
	EditorHandle h = @open(&app, "alpha alphabet al");
	kit::Editor* e = h.get(&app)!!;
	Color red = qbui::rgb(0xff0000);
	Color blue = qbui::rgb(0x0000ff);
	Color green = qbui::rgb(0x00ff00);
	e.completion_look = { .own_box = true, .box = { .bg = green }, .text = red, .selection = blue };
	press(&app, END);
	press(&app, SPACE, { .ctrl = true });

	Element* popup = find_popup(app.root_tree());
	test::@check(popup != null);
	test::eq(popup.style.bg, green);
	Element* first = completion_row(popup, 0);
	test::eq(first.style.bg, blue); // the chosen word
	test::eq(first.first_child.style.color, red); // the label, beside its detail
}

fn void choosing_past_the_shown_rows_scrolls_the_completion_list() {
	App app;
	defer app.free();
	DString words;
	defer words.free();
	for (int i = 0; i < 30; i++) words.appendf("w%02d ", i);
	words.append("w");
	EditorHandle h = @open(&app, words.str_view());
	kit::Editor* e = h.get(&app)!!;
	press(&app, END);
	press(&app, SPACE, { .ctrl = true });
	test::eq(e.matches.len(), 30);
	Element* popup = find_popup(app.root_tree());
	float shown = popup.first_child.rect.h;
	test::eq(shown, (float)kit::COMPLETION_ROWS * 25); // rows of 13 px text and 12 px padding
	test::eq(e.completion_scroll.y, 0);

	for (int i = 0; i < 15; i++) press(&app, DOWN);
	@step(&app); // the list reveals the chosen row as it renders
	popup = find_popup(app.root_tree());
	Element* row = completion_row(popup, 15);
	test::@check(row != null, "the chosen row renders");
	flex::Rect list = popup.first_child.rect;
	test::@check(row.rect.y >= list.y && row.rect.y + row.rect.h <= list.y + list.h, "the chosen row is in view");

	press(&app, PAGE_DOWN);
	press(&app, PAGE_DOWN);
	@step(&app);
	test::eq(e.chosen, 29); // stops at the last
	popup = find_popup(app.root_tree());
	test::@check(completion_row(popup, 29) != null);
	press(&app, PAGE_UP);
	test::@check(e.chosen < 29);
}

fn void a_long_completion_detail_ends_in_an_ellipsis_within_the_widest_list() {
	App app;
	defer app.free();
	EditorHandle h = @open(&app, "x");
	kit::Editor* e = h.get(&app)!!;
	DString detail;
	defer detail.free();
	for (int i = 0; i < 40; i++) detail.appendf("int arg%d, ", i);
	e.show_completions({ { .label = "call", .detail = detail.str_view() } }, 0);
	h.notify(&app);
	@pool() {
		app.frame();
		qbui::layout(app.root_tree(), 2000, 300, &app.fonts);
		Element* popup = find_popup(app.root_tree());
		test::@check(popup.rect.w <= kit::COMPLETION_MAX_WIDTH, "popup %s", popup.rect);
		Element* text = find_text(popup, detail.str_view());
		test::@check(text.rect.x + text.rect.w <= popup.rect.x + popup.rect.w, "the detail ends inside the list");
		test::@check(text.rect.w > 0, "the detail still shows a part");
	};
}

fn void clicking_a_completion_puts_it_in() {
	App app;
	defer app.free();
	EditorHandle h = @open(&app, "alpha alphabet al");
	press(&app, END);
	press(&app, SPACE, { .ctrl = true });
	Element* popup = find_popup(app.root_tree());
	test::@check(popup != null);
	flex::Rect item = completion_row(popup, 1).rect; // "alphabet"
	float x = item.x + item.w / 2;
	float y = item.y + item.h / 2;
	app.pointer({ .kind = POINTER_DOWN, .x = x, .y = y, .button = qbui::LEFT_BUTTON, .clicks = 1 });
	app.pointer({ .kind = POINTER_UP, .x = x, .y = y, .button = qbui::LEFT_BUTTON });
	@step(&app);
	@expect(&app, h, "alpha alphabet alphabet");
}

fn void a_word_drag_goes_on_after_the_text_shrank() {
	App app;
	defer app.free();
	EditorHandle h = @open(&app, "one two");
	kit::Editor* e = h.get(&app)!!;
	float y = e.row_height * 0.5f;
	app.pointer({ .kind = POINTER_DOWN, .x = 390, .y = y, .button = qbui::LEFT_BUTTON, .clicks = 2 });
	@step(&app);
	press(&app, BACKSPACE);
	@expect(&app, h, "one ");
	app.pointer({ .kind = POINTER_MOVE, .x = 395, .y = y, .button = qbui::LEFT_BUTTON });
	@step(&app);
	test::@check(e.selections[0].caret <= 4 && e.selections[0].anchor <= 4);
}

fn void a_word_drag_keeps_to_character_starts_after_the_text_shrank() {
	App app;
	defer app.free();
	EditorHandle h = @open(&app, "ab \u3042\u3044\u3046");
	kit::Editor* e = h.get(&app)!!;
	float y = e.row_height * 0.5f;
	app.pointer({ .kind = POINTER_DOWN, .x = e.text_left + 1, .y = y, .button = qbui::LEFT_BUTTON, .clicks = 2 });
	@step(&app);
	press(&app, BACKSPACE);
	@expect(&app, h, " \u3042\u3044\u3046");

	// the word's end, 2, is now inside the first full-width character
	app.pointer({ .kind = POINTER_MOVE, .x = e.text_left + 1, .y = y, .button = qbui::LEFT_BUTTON });
	@step(&app);
	rope::Rope* r = &e.buffer.text;
	foreach (at : (sz[]) { e.selections[0].anchor, e.selections[0].caret }) {
		test::@check(at == r.len() || !conv::is_cont(r.byte_at(at)), "offset %d inside a character", at);
	}
}

fn void tab_goes_into_the_editor_and_ctrl_tab_moves_the_focus() {
	App app;
	defer app.free();
	EditorHandle h = @open(&app, "x");
	press(&app, TAB);
	@pool() {
		test::@check(h.get(&app)!!.text(tmem) != "x", "tab put in spaces");
	};
	String before = h.get(&app)!!.text(mem);
	defer before.free(mem);
	press(&app, TAB, { .ctrl = true });
	@expect(&app, h, before);
}

fn void a_completion_keeps_the_selected_start_of_its_word() {
	App app;
	defer app.free();
	EditorHandle h = @open(&app, "foobar foo");
	kit::Editor* e = h.get(&app)!!;
	e.set_caret(10, 7);
	press(&app, SPACE, { .ctrl = true });
	test::@check(e.completing);
	press(&app, ENTER);
	@expect(&app, h, "foobar foobar");
}

fn void an_editor_without_a_font_shows_an_empty_box() {
	App app;
	app.init(mem);
	defer app.free();
	EditorHandle h = entity::create(&app, kit::editor("text"));
	app.set_root(h);
	app.frame();
	test::@check(app.root_tree() != null);
}

fn void a_caret_with_nothing_to_delete_moves_with_the_deletions_before_it() {
	App app;
	defer app.free();
	EditorHandle h = @open(&app, "ab\ncd");

	press(&app, RIGHT);
	press(&app, RIGHT);
	add_caret_below(&app); // carets at the end of both lines; the second has nothing after it
	press(&app, DELETE);
	@expect(&app, h, "abcd");
	kit::Editor* e = h.get(&app)!!;
	test::eq(e.selections.len(), 2);
	test::eq(e.selections[0].caret, 2);
	test::eq(e.selections[1].caret, 4); // was 5, past the end
}

fn void undoing_a_backspace_puts_the_caret_back_without_a_selection() {
	App app;
	defer app.free();
	EditorHandle h = @open(&app, "hello");

	press(&app, END);
	press(&app, BACKSPACE);
	undo_or_redo(&app, false);
	@expect(&app, h, "hello");
	kit::Editor* e = h.get(&app)!!;
	test::eq(e.selections[0].anchor, 5);
	test::eq(e.selections[0].caret, 5);
}

fn void a_press_counts_from_the_padding_of_a_box_of_its_own() {
	App app;
	defer app.free();
	EditorHandle h = @open(&app, "first\nsecond\nthird");
	kit::Editor* e = h.get(&app)!!;
	e.look = { .own_box = true, .box = { .p = 30 } };
	h.notify(&app);
	@step(&app);
	@step(&app);

	float y = 30 + e.row_height * 0.5f; // the middle of the first row, below the padding
	app.pointer({ .kind = POINTER_DOWN, .x = e.text_left + 1, .y = y, .button = qbui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_UP, .x = e.text_left + 1, .y = y, .button = qbui::LEFT_BUTTON });
	@step(&app);
	test::eq(e.selections[0].caret, 0);
	test::@check(e.text_left > 30, "the text starts after the padding");
}

fn void a_look_made_from_the_theme_follows_a_theme_change() {
	App app;
	defer app.free();
	EditorHandle h = @open(&app, "text");
	kit::Editor* e = h.get(&app)!!;
	e.look_of = &look_from;
	app.set_theme(qbui::LIGHT, (Duration)0);
	@step(&app);
	test::eq(e.look.box.bg, qbui::LIGHT.background);

	app.set_theme(qbui::DARK, (Duration)0);
	@step(&app);
	test::eq(e.look.box.bg, qbui::DARK.background);
	test::eq(e.look.caret, qbui::DARK.primary);
}

fn void line_numbers_line_up_on_the_right() {
	App app;
	defer app.free();
	@open(&app, "1\n2\n3\n4\n5\n6\n7\n8\n9\n10");
	@step(&app);

	Element* one = find_text(app.root_tree(), "1");
	Element* ten = find_text(app.root_tree(), "10");
	test::@check(one && ten);
	test::@check(one.rect.w < ten.rect.w, "each number is as wide as its digits");
	test::eq(one.rect.x + one.rect.w, ten.rect.x + ten.rect.w);
}

fn void rows_take_the_line_height_of_a_box_of_its_own() {
	App app;
	defer app.free();
	EditorHandle h = @open(&app, "first\nsecond");
	kit::Editor* e = h.get(&app)!!;
	e.look = { .own_box = true, .box = { .line_height = 3 } };
	h.notify(&app);
	@step(&app);

	test::eq(e.row_height, app.theme.font_size.md * 3);
}

fn void the_caret_shows_above_the_bottom_with_the_padding_of_a_box_of_its_own() {
	App app;
	defer app.free();
	DString lines;
	lines.init(mem);
	defer lines.free();
	for (int i = 0; i < 100; i++) lines.appendf("line %d\n", i);
	EditorHandle h = @open(&app, lines.str_view());
	kit::Editor* e = h.get(&app)!!;
	e.look = { .own_box = true, .box = { .p = 30 } };
	h.notify(&app);
	@step(&app);
	@step(&app);

	e.set_caret(lines.len() - 1);
	press(&app, LEFT);
	@step(&app);
	sz line = e.buffer.text.line_of(e.selections[0].caret);
	float bottom = e.text_top + e.rows.top(line) + e.row_height;
	test::@check(
		bottom <= e.scroll.y + e.scroll.view_h,
		"row bottom %f below the view %f",
		bottom,
		e.scroll.y + e.scroll.view_h
	);
}

fn void a_highlighter_gets_its_data_the_row_and_the_line_without_the_composition() {
	App app;
	defer app.free();
	EditorHandle h = @open(&app, "ab\ncd\nef");
	Asked asked;
	kit::Editor* e = h.get(&app)!!;
	e.highlight = &color_all;
	e.hook_data = &asked;
	h.notify(&app);
	@step(&app);
	test::eq(asked.last_row, 2);
	test::@check(asked.editor == e);

	press(&app, RIGHT);
	app.text({ .kind = COMPOSE, .text = "かな", .selection_start = -1 });
	@step(&app);
	test::eq((String)asked.first[:asked.first_len], "ab");
	Element* line = find_text(app.root_tree(), "aかなb");
	test::@check(line != null && line.runs.len == 1 && line.runs[0].start == 0 && line.runs[0].end == "aかなb".len);
}

fn void the_buffers_change_hook_gets_the_editors_hook_data() {
	App app;
	defer app.free();
	EditorHandle h = @open(&app, "ab");
	int changes;
	kit::Editor* e = h.get(&app)!!;
	e.buffer.on_change = &count_changes;
	e.hook_data = &changes;
	app.type_text("x");
	test::eq(changes, 1);
	press(&app, BACKSPACE);
	test::eq(changes, 2);
	e.set_text("new");
	test::eq(changes, 3);
}

fn void gutter_marks_draw_left_of_the_line_numbers_and_move_the_text_right() {
	App app;
	defer app.free();
	EditorHandle h = @open(&app, "ab\ncd\nef");
	kit::Editor* e = h.get(&app)!!;
	float plain = e.text_left;
	Asked asked;
	e.marker = &mark_second;
	e.hook_data = &asked;
	e.marker_width = 18;
	h.notify(&app);
	@step(&app);
	test::eq(asked.rows, 3);
	test::eq(e.text_left, plain + 18);
	Element* mark = find_text(app.root_tree(), "E");
	Element* number = find_text(app.root_tree(), "2");
	test::@check(mark != null && number != null);
	test::@check(mark.rect.x + mark.rect.w <= number.rect.x, "mark %s left of %s", mark.rect, number.rect);
	test::@check(
		mark.rect.y < number.rect.y + e.row_height && number.rect.y < mark.rect.y + e.row_height,
		"on the same row"
	);
}

fn void an_app_answers_completion_requests_with_items_that_replace_the_typed_word() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	kit::Editor code = kit::editor("");
	code.app_completes = true;
	code.complete_after = ".";
	EditorHandle h = entity::create(&app, code);
	entity::Handle{Asker} asker = entity::create(&app, (Asker) { .editor = h });
	app.set_root(asker);
	app.set_focus(h.index, h.generation);
	@step(&app);

	type(&app, "io.");
	test::eq(asker.get(&app)!!.asked, 1);
	type(&app, "pr");
	test::eq(asker.get(&app)!!.asked, 1); // not while the list is closed
	press(&app, SPACE, { .ctrl = true });
	test::eq(asker.get(&app)!!.asked, 2);
	h.get(&app)!!.complete_words = true;
	type(&app, "i");
	test::eq(asker.get(&app)!!.asked, 3); // typing a word asks too
	press(&app, BACKSPACE);

	kit::Editor* e = h.get(&app)!!;
	e.show_completions(
		{ { .label = "print", .detail = "fn void(String)" }, { .label = "printn", .insert = "printn()" } },
		3
	);
	h.notify(&app);
	@step(&app);
	test::@check(shows_text(app.root_tree(), "fn void(String)"));
	press(&app, DOWN);
	press(&app, ENTER);
	@expect(&app, h, "io.printn()");
}

fn void resting_the_pointer_on_a_word_asks_the_app_and_shows_its_answer_until_the_pointer_leaves_the_word() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	app.set_time((Duration)0);
	EditorHandle h = entity::create(&app, kit::editor("hello world\nnext"));
	entity::Handle{Hoverer} hoverer = entity::create(&app, (Hoverer) { .editor = h });
	app.set_root(hoverer);
	@step(&app);
	@step(&app);

	Element* line = find_text(app.root_tree(), "hello world");
	float[<2>] at = { line.rect.x + line.rect.w * 7.5f / 11, line.rect.y + 2 }; // over the 'o' of world, byte 7
	float hello = line.rect.x + 2; // the tree is made again by the frames below
	app.pointer({ .kind = POINTER_MOVE, .x = at.x, .y = at.y });
	@step(&app);
	test::eq(hoverer.get(&app)!!.asked, 0);
	app.set_time(kit::HOVER_DELAY + qbui::ms(10));
	@step(&app);
	@step(&app);
	test::eq(hoverer.get(&app)!!.asked, 1);
	test::@check(find_popup(app.root_tree()) != null && shows_text(app.root_tree(), "fn void world()"));
	Element* hover = find_text(app.root_tree(), "fn void world()");
	test::eq(hover.runs.len, 1);
	test::@check(hover.runs[0].underline && hover.runs[0].end == 2, "the hover keeps the app's runs");

	app.pointer({ .kind = POINTER_MOVE, .x = at.x + 3, .y = at.y }); // still in world
	@step(&app);
	test::@check(find_popup(app.root_tree()) != null);
	app.pointer({ .kind = POINTER_MOVE, .x = hello, .y = at.y });
	@step(&app);
	test::@check(find_popup(app.root_tree()) == null);
}

fn void escape_collapses_a_selection_and_otherwise_goes_up_to_the_app() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	EditorHandle h = entity::create(&app, kit::editor("hello"));
	entity::Handle{Escaper} escaper = entity::create(&app, (Escaper) { .editor = h });
	app.set_root(escaper);
	app.set_focus(h.index, h.generation);
	@step(&app);
	kit::Editor* e = h.get(&app)!!;
	e.select(1, 3);

	press(&app, ESCAPE);
	test::eq(escaper.get(&app)!!.escapes, 0);
	test::eq(e.selection().anchor, e.caret());
	press(&app, ESCAPE);
	test::eq(escaper.get(&app)!!.escapes, 1);
}

fn void select_moves_the_caret_and_reveals_it_once_the_editor_is_laid_out() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	DString lines;
	lines.init(mem);
	defer lines.free();
	for (int i = 0; i < 100; i++) lines.appendf("line %d\n", i);
	EditorHandle h = entity::create(&app, kit::editor(lines.str_view()));
	kit::Editor* e = h.get(&app)!!;
	sz at = lines.str_view().index_of("line 80")!!;
	e.select(at, at + 4); // before the first render and layout

	app.step(400, 300); // the layout sizes it, so it renders again and reveals
	test::eq(e.caret(), at + 4);
	test::eq(e.selection().anchor, at);
	test::@check(!e.revealing);
	sz line = e.buffer.text.line_of(e.caret());
	float top = e.text_top + e.rows.top(line);
	test::@check(top >= e.scroll.y && top + e.row_height <= e.scroll.y + e.scroll.view_h, "line %d not in view", line);

	h.@change(&app ; kit::Editor* changed) {
		changed.select(0, 0);
	};
	app.step();
	test::eq(e.scroll.y, 0f);
	e.select(at, at, reveal: false);
	h.notify(&app);
	app.step();
	test::eq(e.scroll.y, 0f);
	e.select(-5, 1_000_000, reveal: false);
	test::eq(e.selection().anchor, 0);
	test::eq(e.caret(), lines.len());
}

fn void whitespace_marks_show_only_when_asked_and_hard_tabs_insert_a_tab() {
	App app;
	defer app.free();
	EditorHandle h = @open(&app, "a b");
	int plain = count_overlays(app.root_tree());
	kit::Editor* e = h.get(&app)!!;
	e.hard_tabs = true;
	e.show_whitespace = ALL;
	press(&app, TAB);
	@expect(&app, h, "\ta b");
	test::eq(count_overlays(app.root_tree()), plain + 2); // a line for the tab, a dot for the space
	e.hard_tabs = false;
	press(&app, TAB);
	@expect(&app, h, "\t    a b");
}

fn void whitespace_marks_pick_the_selection_or_the_boundaries() {
	int none = overlays_with(NONE);
	test::eq(overlays_with(ALL), none + 5);
	test::eq(overlays_with(BOUNDARY), none + 4); // not the single space between b and c
	test::eq(overlays_with(SELECTION), none + 3);
}

fn void enter_keeps_the_indent_and_adds_a_level_after_a_bracket_in_one_undo_step() {
	App app;
	defer app.free();
	EditorHandle h = @open(&app, "  a\n\tb {");
	kit::Editor* e = h.get(&app)!!;
	e.set_caret(3);
	e.add_caret(e.buffer.text.len());
	press(&app, ENTER);
	@expect(&app, h, "  a\n  \n\tb {\n\t    ");
	undo_or_redo(&app, false);
	@expect(&app, h, "  a\n\tb {");
	e.auto_indent = false;
	e.set_caret(3);
	press(&app, ENTER);
	@expect(&app, h, "  a\n\n\tb {");
}

fn void the_bracket_at_the_caret_and_its_pair_are_outlined() {
	App app;
	defer app.free();
	EditorHandle h = @open(&app, "f(a[0], (b)) x");
	int plain = count_overlays(app.root_tree());
	h.@change(&app ; kit::Editor* ed) {
		ed.match_brackets = true;
		ed.set_caret(2); // after the first '('
	};
	@step(&app);
	test::eq(count_overlays(app.root_tree()), plain + 2);
	h.@change(&app ; kit::Editor* ed) {
		ed.set_caret(14); // after x
	};
	@step(&app);
	test::eq(count_overlays(app.root_tree()), plain);
	h.@change(&app ; kit::Editor* ed) {
		ed.set_text("f(a");
		ed.set_caret(2); // after a '(' that is never closed
	};
	@step(&app);
	test::eq(count_overlays(app.root_tree()), plain);
}

fn void indent_guides_mark_each_level_of_spaces_or_tabs() {
	App app;
	defer app.free();
	EditorHandle h = @open(&app, "      x\n\t\ty\nz");
	int plain = count_overlays(app.root_tree());
	h.get(&app)!!.show_indent_guides = true;
	h.notify(&app);
	@step(&app);
	test::eq(count_overlays(app.root_tree()), plain + 4); // columns 0 and 4 of the spaces, one per tab, none for z
}
