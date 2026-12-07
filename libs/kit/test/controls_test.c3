module qbui::kit::controls_test;
import qbui;

fn int count_popups(Element* e) {
	int n = e.popup ? 1 : 0;
	for (Element* c = e.first_child; c; c = c.next) n += count_popups(c);
	return n;
}

fn Element* find_text(Element* e, String text) {
	if (e.text == text) return e;
	for (Element* c = e.first_child; c; c = c.next) {
		Element* found = find_text(c, text);
		if (found) return found;
	}
	return null;
}

// Looks of an app's own: the kit's, with one field changed.
fn kit::ListBoxLook tall_rows(Theme* t) {
	kit::ListBoxLook look = kit::list_box_look(t);
	look.row_height = 40;
	return look;
}

fn kit::SliderLook thick_rail(Theme* t) {
	kit::SliderLook look = kit::slider_look(t);
	look.rail.h = 6;
	return look;
}

fn kit::SelectLook tall_options(Theme* t) {
	kit::SelectLook look = kit::select_look(t);
	look.row_height = 40;
	return look;
}

module qbui::kit::controls_test @test;
import qbui, qbui::kit, qbui::entity, std::time, std::collections::list;

const String NOTO = "../../test/fonts/NotoSansJP.ttf";

// A form with one of each stateless control, and the values they change.
struct Form {
	int pressed;
	bool checked;
	usz choice;
	bool on;
	usz tab;
	bool confirming;
}

fn void Form.press(&self, Cx* cx) => self.pressed++;

fn void Form.check(&self, Cx* cx) => self.checked = !self.checked;

fn void Form.choose(&self, Cx* cx, usz index) => self.choice = index;

fn void Form.flip(&self, Cx* cx) => self.on = !self.on;

fn void Form.show(&self, Cx* cx, usz index) => self.tab = index;

fn void Form.cancel(&self, Cx* cx) => self.confirming = false;

fn void Form.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN, .align = START, .gap = 4 }) {
		kit::button(cx, "Press", cx.on_click(&Form.press), PRIMARY);
		kit::checkbox(cx, "Check", self.checked, cx.on_click(&Form.check));
		kit::@radio_group(cx, { "a", "b", "c" }, self.choice, &Form.choose);
		kit::toggle_switch(cx, "Switch", self.on, cx.on_click(&Form.flip));
		kit::@tabs(cx, { "one", "two" }, self.tab, &Form.show);
		kit::@tooltip(cx, "a tip") {
			cx.text("hover me");
		};
		if (self.confirming) {
			kit::@dialog(cx, "Sure?", cx.on_click(&Form.cancel)) {
				kit::button(cx, "Cancel", cx.on_click(&Form.cancel));
			};
		}
	};
}

macro void @step(App* app) {
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 400, 600, tmem, &app.fonts);
	};
}

macro void press(App* app, Key key) {
	app.key({ .kind = KEY_DOWN, .key = key });
	app.key({ .kind = KEY_UP, .key = key });
	@step(app);
}

macro entity::Handle{Form} @form(App* app) {
	app.init(mem);
	app.load_font(NOTO)!!;
	app.set_time((Duration)0);
	entity::Handle{Form} h = entity::create(app, (Form) { });
	app.set_root(h);
	@step(app);
	return h;
}

fn void each_control_answers_its_keys_once_tab_reaches_it() {
	App app;
	entity::Handle{Form} h = @form(&app);
	defer app.free();
	Form* f = h.get(&app)!!;

	press(&app, TAB); // the button
	press(&app, ENTER);
	press(&app, SPACE);
	test::eq(f.pressed, 2);

	press(&app, TAB); // the checkbox
	press(&app, SPACE);
	test::@check(f.checked);

	press(&app, TAB); // the first radio button
	press(&app, DOWN);
	test::eq(f.choice, (usz)1);
	press(&app, DOWN);
	test::eq(f.choice, (usz)2); // on from the chosen one
	press(&app, DOWN);
	press(&app, UP);
	test::@check(f.choice == 2, "up from the first wraps to the last");

	for (int i = 0; i < 3; i++) press(&app, TAB); // past the other radio buttons to the switch
	press(&app, SPACE);
	test::@check(f.on);

	press(&app, TAB); // the first tab
	press(&app, RIGHT);
	test::eq(f.tab, (usz)1);
}

fn void escape_closes_a_dialog_and_its_scrim_takes_presses() {
	App app;
	entity::Handle{Form} h = @form(&app);
	defer app.free();
	Form* f = h.get(&app)!!;
	f.confirming = true;
	(void)h.notify(&app);
	@step(&app);

	Element* button = app.root_tree().first_child;
	app.pointer({ .kind = POINTER_DOWN, .x = button.rect.x + 4, .y = button.rect.y + 4, .button = qbui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_UP, .x = button.rect.x + 4, .y = button.rect.y + 4, .button = qbui::LEFT_BUTTON });
	@step(&app);
	test::@check(f.pressed == 0, "the scrim covers the button");

	press(&app, ESCAPE);
	test::@check(!f.confirming);
}

fn void tab_keeps_the_focus_inside_an_open_dialog() {
	App app;
	entity::Handle{Form} h = @form(&app);
	defer app.free();
	Form* f = h.get(&app)!!;
	f.confirming = true;
	(void)h.notify(&app);
	@step(&app);

	for (int i = 0; i < 3; i++) {
		press(&app, TAB);
		Element* focused = app.focused_element(app.root_tree());
		test::@check(
			focused && focused.first_child && focused.first_child.text == "Cancel",
			"Tab %d stays on Cancel",
			i
		);
	}
}

fn void keys_do_not_reach_the_focused_control_behind_an_open_dialog() {
	App app;
	entity::Handle{Form} h = @form(&app);
	defer app.free();
	Form* f = h.get(&app)!!;
	press(&app, TAB); // the button
	f.confirming = true;
	(void)h.notify(&app);
	@step(&app);

	press(&app, ENTER);
	press(&app, SPACE);
	test::eq(f.pressed, 0);
}

fn void a_tooltip_shows_once_the_pointer_rests_and_hides_when_it_leaves() {
	App app;
	entity::Handle{Form} h = @form(&app);
	defer app.free();
	@step(&app); // the tooltip's global renders the view again

	Element* tip = app.root_tree().first_child;
	while (tip && (!tip.first_child || tip.first_child.text != "hover me")) tip = tip.next;
	test::@check(tip != null);
	app.pointer({ .kind = POINTER_MOVE, .x = tip.rect.x + 2, .y = tip.rect.y + 2 });
	@step(&app);
	kit::Tips* tips = qbui::global_handle(&app, kit::Tips)!!.get(&app)!!;
	test::@check(tips.shown == 0, "not before the delay");

	app.set_time(kit::TOOLTIP_DELAY + qbui::ms(10));
	@step(&app);
	test::ne(tips.shown, (usz)0);

	app.pointer({ .kind = POINTER_MOVE, .x = 390, .y = 590 });
	@step(&app);
	test::eq(tips.shown, (usz)0);
}

struct TipBar {
	int pressed;
}

fn void TipBar.press(&self, Cx* cx) => self.pressed++;

fn void TipBar.render(&self, Cx* cx) {
	cx.@div({ .gap = 4 }) {
		kit::button(cx, "Before", cx.on_click(&TipBar.press));
		kit::@tooltip(cx, "saves", side: RIGHT) {
			kit::button(cx, "Save", cx.on_click(&TipBar.press));
		};
	};
}

fn void a_tooltip_shows_while_the_focus_is_inside_it() {
	App app;
	app.init(mem);
	defer app.free();
	app.set_time((Duration)0);
	entity::Handle{TipBar} h = entity::create(&app, (TipBar) { });
	app.set_focus(h.index, h.generation);
	@step(&app);
	@step(&app);
	kit::Tips* tips = qbui::global_handle(&app, kit::Tips)!!.get(&app)!!;

	press(&app, TAB); // to "Save"
	app.set_time(kit::TOOLTIP_DELAY + qbui::ms(10));
	@step(&app);
	test::ne(tips.shown, (usz)0);
	press(&app, TAB); // back to "Before"
	test::eq(tips.shown, (usz)0);
}

struct TipRows {
	int pressed;
}

fn void TipRows.press(&self, Cx* cx) => self.pressed++;

fn void TipRows.render(&self, Cx* cx) {
	cx.@div({ .gap = 4 }) {
		for (int i = 0; i < 2; i++) {
			kit::@tooltip(cx, "delete") {
				kit::button(cx, "Delete", cx.on_click(&TipRows.press));
			};
		}
	};
}

fn void tooltips_made_in_a_loop_show_one_at_a_time() {
	App app;
	app.init(mem);
	defer app.free();
	app.set_time((Duration)0);
	entity::Handle{TipRows} h = entity::create(&app, (TipRows) { });
	app.set_root(h);
	@step(&app);
	press(&app, TAB); // to the first row
	app.set_time(kit::TOOLTIP_DELAY + qbui::ms(10));
	@step(&app);
	@step(&app);
	test::eq(count_popups(app.root_tree()), 1);
}

fn void a_slider_moves_by_steps_and_to_its_ends_and_follows_the_pointer() {
	App app;
	app.init(mem);
	defer app.free();
	app.set_time((Duration)0);
	entity::Handle{kit::Slider} h = entity::create(&app, kit::slider(0.5, 0, 10, 1, width: 116));
	app.set_root(h);
	@step(&app);
	kit::Slider* s = h.get(&app)!!;
	test::@check(s.value == 1f, "set on a step");
	app.set_focus(h.index, h.generation);
	press(&app, RIGHT);
	test::eq(s.value, 2f);
	press(&app, END);
	test::eq(s.value, 10f);
	press(&app, HOME);
	test::eq(s.value, 0f);

	// the track is 116 - 16 = 100 pixels; x = 8 + 50 is halfway
	app.pointer({ .kind = POINTER_DOWN, .x = 58, .y = 8, .button = qbui::LEFT_BUTTON });
	@step(&app);
	test::eq(s.value, 5f);
	app.pointer({ .kind = POINTER_MOVE, .x = 300, .y = 8 });
	app.pointer({ .kind = POINTER_UP, .x = 300, .y = 8, .button = qbui::LEFT_BUTTON });
	@step(&app);
	test::@check(s.value == 10f, "dragged past the end");
	app.pointer({ .kind = POINTER_DOWN, .x = 58, .y = 8, .button = 3 });
	app.pointer({ .kind = POINTER_UP, .x = 58, .y = 8, .button = 3 });
	@step(&app);
	test::@check(s.value == 10f, "another button leaves it");
}

fn void a_select_steps_while_closed_and_chooses_from_its_open_list() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	app.set_time((Duration)0);
	entity::Handle{kit::Select} h = entity::create(&app, kit::select({ "red", "green", "blue" }));
	app.set_root(h);
	@step(&app);
	kit::Select* s = h.get(&app)!!;
	app.set_focus(h.index, h.generation);

	press(&app, DOWN);
	test::eq(s.selected, (usz)1);
	press(&app, ENTER);
	test::@check(s.open);
	press(&app, DOWN);
	press(&app, ENTER);
	test::@check(!s.open);
	test::eq(s.selected, (usz)2);
	press(&app, SPACE);
	press(&app, ESCAPE);
	test::@check(!s.open);
	test::eq(s.selected, (usz)2);
}

fn void a_long_select_list_scrolls_to_the_highlighted_option() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	app.set_time((Duration)0);
	String[] options = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15", "16" };
	entity::Handle{kit::Select} h = entity::create(&app, kit::select(options));
	app.set_root(h);
	@step(&app);
	kit::Select* s = h.get(&app)!!;
	app.set_focus(h.index, h.generation);

	press(&app, ENTER);
	test::@check(s.open && s.list.y == 0);
	for (int i = 0; i < 15; i++) press(&app, DOWN);
	test::eq(s.highlighted, (usz)15);
	test::@check(s.list.max_y > 0, "the list is taller than its window");
	test::@check(s.list.y > 0, "the list scrolled down to the last option");
}

fn void a_select_list_opens_at_its_choice_the_first_time() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	app.set_time((Duration)0);
	String[] options = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15", "16" };
	entity::Handle{kit::Select} h = entity::create(&app, kit::select(options, selected: 15));
	app.set_root(h);
	@step(&app);
	kit::Select* s = h.get(&app)!!;
	app.set_focus(h.index, h.generation);
	press(&app, ENTER);
	test::@check(s.list.y > 0, "opened scrolled to the chosen option");
}

fn void a_select_list_is_as_wide_as_its_widest_option() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	String[] options = { "a", "a much longer option than the select" };
	entity::Handle{kit::Select} h = entity::create(&app, kit::select(options));
	app.set_root(h);
	@step(&app);
	kit::Select* s = h.get(&app)!!;
	app.set_focus(h.index, h.generation);

	press(&app, ENTER);
	Element* list = app.root_tree().first_child;
	while (list && !list.popup) list = list.next;
	test::@check(list != null);
	test::gt(list.rect.w, s.width);
}

// Places a list box at its own size; the root element takes the window's.
struct Holder {
	entity::Handle{kit::ListBox} list;
}

fn void Holder.render(&self, Cx* cx) {
	cx.@div({ .align = START }) {
		cx.view(self.list);
	};
}

fn void a_list_box_keeps_its_selection_in_view() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	app.set_time((Duration)0);
	String[] items = { "a", "b", "c", "d", "e", "f", "g", "h", "i", "j" };
	entity::Handle{kit::ListBox} h = entity::create(&app, kit::list_box(items, width: 100, height: 60));
	entity::Handle{Holder} holder = entity::create(&app, (Holder) { h });
	app.set_root(holder);
	@step(&app);
	kit::ListBox* list = h.get(&app)!!;
	app.set_focus(h.index, h.generation);

	press(&app, END);
	test::eq(list.selected, (usz)9);
	test::@check(list.scroll.y > 0, "scrolled to the last item");
	press(&app, UP);
	test::eq(list.selected, (usz)8);
	press(&app, HOME);
	test::eq(list.selected, (usz)0);
	test::eq(list.scroll.y, 0f);
}

// A parent that counts the changes its slider and select send.
struct Settings {
	entity::Handle{kit::Slider} volume;
	entity::Handle{kit::Select} color;
	entity::Handle{kit::TextField} name;
	entity::Handle{kit::Editor} notes;
	int volume_changes;
	int color_changes;
	int text_changes;
}

fn void Settings.text_changed(&self, Cx* cx) => self.text_changes++;

fn void Settings.volume_changed(&self, Cx* cx) => self.volume_changes++;

fn void Settings.color_changed(&self, Cx* cx) => self.color_changes++;

fn void Settings.render(&self, Cx* cx) {
	kit::on_change(cx, self.volume, cx.on_click(&Settings.volume_changed));
	kit::on_change(cx, self.color, cx.on_click(&Settings.color_changed));
	kit::on_change(cx, self.name, cx.on_click(&Settings.text_changed));
	kit::on_change(cx, self.notes, cx.on_click(&Settings.text_changed));
	cx.@div({ .flex = COLUMN, .align = START }) {
		cx.view(self.volume);
		cx.view(self.color);
		cx.view(self.name);
		cx.@div({ .h = 100, .w = 200 }) {
			cx.view(self.notes);
		};
	};
}

fn void components_send_on_change_only_when_the_user_changes_them() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	app.set_time((Duration)0);
	Settings settings = {
		.volume = entity::create(&app, kit::slider(5, 0, 10, 1)),
		.color = entity::create(&app, kit::select({ "red", "green" })),
		.name = entity::create(&app, kit::text_field()),
		.notes = entity::create(&app, kit::editor()),
	};
	entity::Handle{Settings} h = entity::create(&app, settings);
	app.set_root(h);
	@step(&app);
	Settings* s = h.get(&app)!!;

	app.set_focus(s.volume.index, s.volume.generation);
	press(&app, RIGHT);
	@step(&app);
	test::eq(s.volume_changes, 1);
	press(&app, END);
	press(&app, END); // already at the end: no change
	@step(&app);
	test::eq(s.volume_changes, 2);
	s.volume.get(&app)!!.set(0); // from code
	@step(&app);
	test::eq(s.volume_changes, 2);

	app.set_focus(s.color.index, s.color.generation);
	press(&app, DOWN);
	@step(&app);
	test::eq(s.color_changes, 1);

	foreach (int i, handle : (uint[2]) { s.name.index, s.notes.index }) {
		uint generation = i ? s.notes.generation : s.name.generation;
		app.set_focus(handle, generation);
		app.text({ .kind = TEXT, .text = "ab" });
		press(&app, LEFT); // moves only
		press(&app, BACKSPACE);
		@step(&app);
		test::eq(s.text_changes, 2 * i + 2);
	}
}

fn void values_and_items_can_be_set_from_code() {
	App app;
	app.init(mem);
	defer app.free();
	kit::Select select = kit::select({ "a", "b", "c" }, 2);
	defer select.free();
	select.set_options({ "x", "y" }, 5);
	test::eq(select.options.len, 2);
	test::eq(select.options[1], "y");
	test::eq(select.selected, (usz)1); // kept within the options

	kit::ListBox list = kit::list_box({ "a" });
	defer list.free();
	list.set_items({ "p", "q", "r" }, 1);
	test::eq(list.items.len, 3);
	test::eq(list.selected, (usz)1);

	kit::TextField field = kit::text_field("old");
	defer field.free();
	field.set_text("new text");
	test::eq(field.text(), "new text");
	test::eq(field.caret, (sz)8);
	test::eq(field.undo.len(), 0);
}

fn void a_text_field_draws_in_the_colors_of_its_look() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	kit::TextField f = kit::text_field("ab", width: 100);
	f.look = { .own_box = true, .box = { .h = 30, .bg = qbui::rgb(0x0000ff) }, .text = qbui::rgb(0xff0000) };
	entity::Handle{kit::TextField} h = entity::create(&app, f);
	app.set_root(h);
	@step(&app);
	@pool() {
		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(app.root_tree(), &quads, null, &app.fonts, 1);
		test::eq(quads[0].background[2], 1f); // the box, blue
		int red = 0;
		foreach (q : quads) if (q.params[3] == 1 && q.background[0] == 1f && q.background[1] == 0f) red++;
		test::eq(red, 2); // a glyph each
	};
}

struct Toolbar {
	int pressed;
}

fn void Toolbar.press(&self, Cx* cx) => self.pressed++;

fn void Toolbar.render(&self, Cx* cx) {
	cx.@div({ .align = START, .gap = 4 }) {
		kit::icon_button(cx, qbui::icon(Lucide.PANEL_LEFT), cx.on_click(&Toolbar.press));
		kit::button(cx, "New", cx.on_click(&Toolbar.press), icon: qbui::icon(Lucide.PLUS));
	};
}

fn void an_icon_button_is_a_square_around_its_icon_and_a_button_shows_its_icon_before_the_label() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Toolbar} bar = entity::create(&app, (Toolbar) { });
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 300, 100, tmem, &app.fonts);
	};
	Element* square = app.root_tree().first_child;
	test::eq(square.rect.w, square.rect.h);
	test::@check(square.first_child.icon != null);
	Element* labelled = square.next;
	test::@check(labelled.first_child.icon != null, "the icon comes first");
	test::@check(labelled.first_child.next.text.len > 0);

	app.pointer({ .kind = POINTER_DOWN, .x = square.rect.x + 4, .y = square.rect.y + 4, .button = qbui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_UP, .x = square.rect.x + 4, .y = square.rect.y + 4, .button = qbui::LEFT_BUTTON });
	app.frame();
	test::eq(bar.get(&app)!!.pressed, 1);
}

fn void an_app_changes_the_row_height_of_a_list_box_in_its_look() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	kit::ListBox value = kit::list_box({ "a", "b" }, width: 100, height: 120);
	value.look_of = &tall_rows;
	entity::Handle{kit::ListBox} h = entity::create(&app, value);
	entity::Handle{Holder} holder = entity::create(&app, (Holder) { h });
	app.set_root(holder);
	@step(&app);
	Element* a = find_text(app.root_tree(), "a").parent;
	Element* b = find_text(app.root_tree(), "b").parent;
	test::eq(a.rect.h, 40f);
	test::eq(b.rect.y - a.rect.y, 40f);
}

fn void an_app_changes_the_rail_of_a_slider_in_its_look() {
	App app;
	app.init(mem);
	defer app.free();
	kit::Slider value = kit::slider(0.5);
	value.look_of = &thick_rail;
	entity::Handle{kit::Slider} h = entity::create(&app, value);
	app.set_root(h);
	@step(&app);
	@step(&app);
	Element* rail = app.root_tree().first_child;
	test::eq(rail.rect.h, 6f);
	test::eq(rail.rect.w, 198f); // the track is 200 wide, inside its border
}

fn void an_app_changes_the_option_height_of_a_select_in_its_look() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	kit::Select value = kit::select({ "one", "two" });
	value.look_of = &tall_options;
	entity::Handle{kit::Select} h = entity::create(&app, value);
	app.set_root(h);
	@step(&app);
	app.set_focus(h.index, h.generation);

	press(&app, ENTER);
	Element* list = app.root_tree().first_child;
	while (list && !list.popup) list = list.next;
	Element* one = find_text(list, "one").parent;
	Element* two = find_text(list, "two").parent;
	test::eq(one.rect.h, 40f);
	test::eq(two.rect.y - one.rect.y, 40f);
}
