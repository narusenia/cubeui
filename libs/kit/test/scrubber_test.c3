module qbui::kit::scrubber_test;
import qbui;

// An app that counts what its scrubber sends.
struct Holder {
	entity::Handle{kit::Scrubber} scrubber;
	int changes;
	int commits;
	int last_axis;
}

fn void Holder.changed(&self, Cx* cx) {
	self.changes++;
	self.last_axis = self.scrubber.get(cx)!!.changed_axis;
}

fn void Holder.committed(&self, Cx* cx) => self.commits++;

fn void Holder.render(&self, Cx* cx) {
	self.scrubber.on_change(cx, cx.handler(&Holder.changed));
	self.scrubber.on_commit(cx, cx.handler(&Holder.committed));
	cx.@div({ .w = 300, .flex = ROW }) {
		cx.view(self.scrubber);
	};
}

module qbui::kit::scrubber_test @test;
import qbui, qbui::entity, flex, std::time;

const String NOTO = "../../test/fonts/NotoSansJP.ttf";

macro entity::Handle{Holder} @open(App* app, kit::Scrubber scrubber) {
	app.init(mem);
	app.load_font(NOTO)!!;
	app.set_time((Duration)0);
	entity::Handle{Holder} h = entity::create(app, (Holder) { .scrubber = entity::create(app, scrubber) });
	app.set_root(h);
	app.step();
	return h;
}

macro void drag(App* app, float x, float to, Modifiers mods = { }) {
	app.pointer({ .kind = POINTER_MOVE, .x = to, .y = 10, .button = qbui::LEFT_BUTTON, .mods = mods });
	app.step();
}

fn void a_drag_moves_the_value_by_its_step_per_pixel_finer_with_shift_and_coarser_with_alt() {
	App app;
	defer app.free();
	entity::Handle{Holder} h = @open(&app, kit::scrubber(10, step: 0.5, decimals: 1, max: 100));
	kit::Scrubber* s = h.get(&app)!!.scrubber.get(&app)!!;

	app.pointer({ .kind = POINTER_DOWN, .x = 50, .y = 10, .button = qbui::LEFT_BUTTON });
	drag(&app, 50, 52);
	test::eq(s.value(), 10.0); // still a press, under the threshold
	drag(&app, 52, 60);
	test::eq(s.value(), 15.0); // 10 pixels from the press
	drag(&app, 60, 70, { .shift = true });
	test::eq(s.value(), 15.5);
	drag(&app, 70, 71, { .alt = true });
	test::eq(s.value(), 20.5);
	drag(&app, 71, 400, { .alt = true });
	test::eq(s.value(), 100.0); // clamped to max
	drag(&app, 400, 399);
	test::eq(s.value(), 99.5); // back from the bound at once
	test::eq(h.get(&app)!!.commits, 0);
	app.pointer({ .kind = POINTER_UP, .x = 399, .y = 10, .button = qbui::LEFT_BUTTON });
	app.step();
	test::eq(h.get(&app)!!.commits, 1);
	test::eq(h.get(&app)!!.changes, 5);
	test::eq(s.editing, -1); // a drag does not open typing
}

fn void a_click_opens_typing_where_enter_takes_a_number_and_escape_keeps_the_old_value() {
	App app;
	defer app.free();
	entity::Handle{Holder} h = @open(&app, kit::scrubber(10, unit: "px"));
	kit::Scrubber* s = h.get(&app)!!.scrubber.get(&app)!!;
	test::@check(qbui::find_text(app.root_tree(), "10px") != null);

	app.click(50, 10);
	test::eq(s.editing, 0);
	test::@check(app.focused(s.input));
	app.type_text("42px"); // replaces the selected number; the unit may be typed
	app.press("enter");
	test::eq(s.value(), 42.0);
	test::eq(s.editing, -1);
	test::@check(app.focused(h.get(&app)!!.scrubber), "the focus goes back");
	test::eq(h.get(&app)!!.commits, 1);

	app.click(50, 10);
	app.type_text("abc");
	app.press("enter");
	test::eq(s.value(), 42.0); // not a number
	app.click(50, 10);
	app.type_text("7");
	app.press("escape");
	test::eq(s.value(), 42.0);
	test::eq(h.get(&app)!!.commits, 1);

	app.click(50, 10);
	app.type_text("8");
	app.blur(); // as a press elsewhere does
	app.step();
	test::eq(s.value(), 8.0);
	test::eq(s.editing, -1);
}

fn void each_axis_of_a_vector_scrubs_and_types_alone_and_tab_moves_between_them() {
	App app;
	defer app.free();
	entity::Handle{Holder} h = @open(
		&app,
		kit::scrubbers({ { .value = 1, .label = "X" }, { .value = 2, .label = "Y" }, { .value = 3, .label = "Z" } })
	);
	kit::Scrubber* s = h.get(&app)!!.scrubber.get(&app)!!;
	flex::Rect y = qbui::find_text(app.root_tree(), "Y").parent.rect;
	flex::Rect x = qbui::find_text(app.root_tree(), "X").parent.rect;
	test::@check(y.x > x.x + x.w, "the axes side by side");

	float middle = y.x + y.w / 2;
	app.pointer({ .kind = POINTER_DOWN, .x = middle, .y = 10, .button = qbui::LEFT_BUTTON });
	drag(&app, middle, middle + 10);
	app.pointer({ .kind = POINTER_UP, .x = middle + 10, .y = 10, .button = qbui::LEFT_BUTTON });
	app.step();
	test::eq(s.value(0), 1.0);
	test::eq(s.value(1), 12.0);
	test::eq(s.value(2), 3.0);
	test::eq(h.get(&app)!!.last_axis, 1);

	app.click(x.x + x.w / 2, 10);
	test::eq(s.editing, 0);
	app.type_text("5");
	app.press("tab");
	test::eq(s.value(0), 5.0);
	test::eq(s.editing, 1);
	app.type_text("6");
	app.press("shift+tab");
	test::eq(s.value(1), 6.0);
	test::eq(s.editing, 0);
	app.press("escape");
	test::eq(s.editing, -1);
	test::eq(s.value(0), 5.0);
	test::eq(s.value(2), 3.0);
}

fn void arrow_keys_step_the_focused_axis_and_enter_opens_typing() {
	App app;
	defer app.free();
	entity::Handle{Holder} h = @open(&app, kit::scrubber(0, step: 2, decimals: 1, min: -5, max: 5));
	kit::Scrubber* s = h.get(&app)!!.scrubber.get(&app)!!;
	app.focus(h.get(&app)!!.scrubber);
	app.step();

	app.press("up");
	test::eq(s.value(), 2.0);
	app.press("shift+up");
	test::eq(s.value(), 2.2);
	app.press("alt+down");
	test::eq(s.value(), -5.0); // clamped to min
	test::eq(h.get(&app)!!.commits, 3);
	app.press("down");
	test::eq(h.get(&app)!!.commits, 3); // nothing moved
	app.press("enter");
	test::eq(s.editing, 0);
}

fn void the_axes_share_the_row_equally_whatever_their_numbers() {
	App app;
	defer app.free();
	entity::Handle{Holder} h = @open(
		&app,
		kit::scrubbers(
			{ { .value = 1, .label = "X" }, { .value = 1234567, .label = "Y" }, { .value = 3, .label = "Z" } }
		)
	);
	float[3] widths;
	foreach (i, label : (String[3]) { "X", "Y", "Z" }) {
		// the label's tag, in the content, in the axis's field
		widths[i] = qbui::find_text(app.root_tree(), label).parent.parent.parent.rect.w;
	}
	test::eq_approx(widths[0], widths[1], delta: 0.01f);
	test::eq_approx(widths[1], widths[2], delta: 0.01f);
	float row = qbui::find_text(app.root_tree(), "X").parent.parent.parent.parent.rect.w;
	float share = (row - 4) / 3; // the row's border and the two lines between axes
	test::eq_approx(widths[0], share, delta: 0.01f);

	h.get(&app)!!.scrubber.get(&app)!!.set(1, 1); // a short number keeps the same widths
	h.get(&app)!!.scrubber.notify(&app);
	app.step();
	test::eq_approx(qbui::find_text(app.root_tree(), "Y").parent.parent.parent.rect.w, widths[1], delta: 0.01f);
}
