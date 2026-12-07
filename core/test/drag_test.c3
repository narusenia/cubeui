module qbui::drag_test @test;
import qbui, qbui::entity;

struct CardId {
	int id;
}

struct Board {
	int dropped_card;
	int dropped_column;
	int drops;
	int clicks;
	int numbers; // drops on the column that takes floats
	int files;
	String first_file;
}

fn void Board.drop(&self, Cx* cx, int column, CardId card) {
	self.dropped_card = card.id;
	self.dropped_column = column;
	self.drops++;
}

fn void Board.click(&self, Cx* cx) => self.clicks++;

fn void Board.take_number(&self, Cx* cx, float value) => self.numbers++;

fn void Board.take_files(&self, Cx* cx, Paths files) {
	self.files = (int)files.paths.len;
	self.first_file = files.paths[0].copy(mem);
}

fn void Board.free(&self) => self.first_file.free(mem);

// a card at 0..20 inside column 0 (0..50), column 1 at 60..110, a column for floats at 120..170, all 100 high
fn void Board.render(&self, Cx* cx) {
	cx.@div({ .align = START, .gap = 10 }, cx.on_drop(&Board.take_files)) {
		cx.@div({ .w = 50, .h = 100, .align = START }, cx.on_drop(&Board.drop, 0)) {
			cx.box({ .w = 20, .h = 20 }, cx.drag((CardId) { 7 }), cx.on_click(&Board.click));
		};
		cx.box({ .w = 50, .h = 100 }, cx.on_drop(&Board.drop, 1));
		cx.box({ .w = 50, .h = 100 }, cx.on_drop(&Board.take_number));
	};
}

macro Board* @open(App* app) {
	app.init(mem);
	entity::Handle{Board} h = entity::create(app, { });
	@step(app);
	return h.get(app)!!;
}

macro void @step(App* app) {
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 200, 100, tmem);
	};
}

macro void drag_to(App* app, float x, float y) {
	app.pointer({ .kind = POINTER_DOWN, .x = 5, .y = 5, .button = 1 });
	app.pointer({ .kind = POINTER_MOVE, .x = x, .y = y });
	app.pointer({ .kind = POINTER_UP, .x = x, .y = y, .button = 1 });
}

fn void a_card_dropped_on_a_column_reaches_its_handler_without_a_click() {
	App app;
	defer app.free();
	Board* b = @open(&app);

	drag_to(&app, 80, 50);
	@step(&app);

	test::eq(b.drops, 1);
	test::eq(b.dropped_card, 7);
	test::eq(b.dropped_column, 1);
	test::eq(b.clicks, 0);
}

fn void a_press_that_hardly_moves_stays_a_click() {
	App app;
	defer app.free();
	Board* b = @open(&app);

	drag_to(&app, 7, 6);
	@step(&app);

	test::eq(b.clicks, 1);
	test::eq(b.drops, 0);
}

fn void a_target_of_another_type_does_not_take_the_value() {
	App app;
	defer app.free();
	Board* b = @open(&app);

	drag_to(&app, 140, 50);
	@step(&app);

	test::eq(b.numbers, 0);
	test::eq(b.drops, 0);
}

fn void the_target_under_a_moving_drag_is_known_for_its_colors() {
	App app;
	defer app.free();
	@open(&app);

	app.pointer({ .kind = POINTER_DOWN, .x = 5, .y = 5, .button = 1 });
	app.pointer({ .kind = POINTER_MOVE, .x = 80, .y = 50 });
	Element* target = app.drop_element(app.root_tree());
	test::@check(target != null);
	test::eq(target.rect.x, 60);

	app.pointer({ .kind = POINTER_MOVE, .x = 140, .y = 50 }); // over the column for floats
	test::@check(app.drop_element(app.root_tree()) == null);
	app.pointer({ .kind = POINTER_UP, .x = 140, .y = 50, .button = 1 });
}

fn void dropped_files_reach_the_handler_that_takes_paths() {
	App app;
	defer app.free();
	Board* b = @open(&app);

	app.drop_file({ .kind = FILE_DROP, .x = 190, .y = 50, .text = "/tmp/a.txt" });
	app.drop_file({ .kind = FILE_DROP, .x = 190, .y = 50, .text = "/tmp/b.txt" });
	test::@check(app.drop_file({ .kind = FILE_DROP_END, .x = 190, .y = 50 }));
	@step(&app);

	test::eq(b.files, 2);
	test::eq(b.first_file, "/tmp/a.txt");
}

fn void escape_cancels_a_moving_drag() {
	App app;
	defer app.free();
	Board* b = @open(&app);

	app.pointer({ .kind = POINTER_DOWN, .x = 10, .y = 10, .button = qbui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_MOVE, .x = 80, .y = 50 });
	test::@check(app.drag.moving);
	app.key({ .kind = KEY_DOWN, .key = ESCAPE });
	test::@check(!app.drag.source);
	app.pointer({ .kind = POINTER_UP, .x = 80, .y = 50, .button = qbui::LEFT_BUTTON });
	@step(&app);
	test::eq(b.drops, 0);
	test::eq(b.clicks, 0);
}

struct Shelf {
	Scroll scroll;
}

// cards in a scroll region 100 high, 1000 high inside
fn void Shelf.render(&self, Cx* cx) {
	cx.@div({ .h = 100, .w = 200, .scroll = &self.scroll, .flex = COLUMN }) {
		cx.box({ .w = 20, .h = 20 }, cx.drag((CardId) { 1 }));
		cx.box({ .w = 20, .h = 980 });
	};
}

fn void a_drag_resting_near_the_edge_of_a_scroll_region_scrolls_it() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Shelf} h = entity::create(&app, { });
	@step(&app);
	Shelf* s = h.get(&app)!!;

	app.pointer({ .kind = POINTER_DOWN, .x = 5, .y = 5, .button = 1 });
	app.pointer({ .kind = POINTER_MOVE, .x = 5, .y = 98 });
	float moved = s.scroll.y;
	test::gt(moved, 0);
	test::@check(app.needs_frame());
	@step(&app);
	@step(&app);
	test::gt(s.scroll.y, moved); // with no further move
	app.pointer({ .kind = POINTER_MOVE, .x = 5, .y = 50 });
	@step(&app);
	test::@check(!app.drag.scrolling);
	app.pointer({ .kind = POINTER_UP, .x = 5, .y = 50, .button = 1 });
}

struct Lane {
	bool showed_target; // a CardId drag was moving at the last render
	bool showed_float; // a float drag was
	bool targeted; // the zone was where the drag would drop, at the last render
	int dropped;
	int pressed; // the button went down on its zone, and with which button
}

fn void Lane.drop(&self, Cx* cx, CardId card) => self.dropped = card.id;

// a card at 0..20; a drop zone at 50..100 only while a card is dragged
fn void Lane.render(&self, Cx* cx) {
	self.showed_target = cx.dragging(CardId);
	self.showed_float = cx.dragging(float);
	cx.@div({ .align = START }) {
		cx.box({ .w = 20, .h = 20 }, cx.drag((CardId) { 3 }));
		if (self.showed_target) cx.box({ .ml = 30, .w = 50, .h = 50 }, cx.on_drop(&Lane.drop));
		self.targeted = cx.drop_target();
	};
}

fn void targets_can_show_only_while_a_value_of_their_type_is_dragged() {
	App app;
	defer app.free();
	app.init(mem);
	entity::Handle{Lane} h = entity::create(&app, (Lane) { });
	@step(&app);
	Lane* lane = h.get(&app)!!;
	test::@check(!lane.showed_target);

	app.pointer({ .kind = POINTER_DOWN, .x = 5, .y = 5, .button = 1 });
	app.pointer({ .kind = POINTER_MOVE, .x = 70, .y = 10 });
	@step(&app); // the drag started: the lane renders again, with its zone
	test::@check(lane.showed_target && !lane.showed_float);
	test::@check(!lane.targeted);
	app.pointer({ .kind = POINTER_MOVE, .x = 75, .y = 10 }); // over the zone now laid out
	@step(&app);
	test::@check(lane.targeted, "the lane renders again when the drop target changes");
	app.pointer({ .kind = POINTER_UP, .x = 75, .y = 10, .button = 1 });
	@step(&app);
	test::eq(lane.dropped, 3);
	test::@check(!lane.showed_target, "the zone goes with the drag");
}

struct Tray {
	entity::Handle{Lane} lane;
}

fn void Lane.press(&self, Cx* cx, int times, PointerEvent event) {
	if (event.kind == POINTER_DOWN) self.pressed += times;
}

// a card at 0..20 and a drop zone at 50..100 whose handlers belong to the lane, not to the tray rendering them
fn void Tray.render(&self, Cx* cx) {
	cx.@div({ .align = START }) {
		cx.box({ .w = 20, .h = 20 }, cx.drag((CardId) { 9 }));
		cx.box(
			{ .ml = 30, .w = 50, .h = 50 },
			cx.on_drop(self.lane, &Lane.drop),
			cx.on_pointer_down(self.lane, &Lane.press, 2)
		);
	};
}

fn void handlers_rendered_by_one_entity_can_run_methods_of_another() {
	App app;
	defer app.free();
	app.init(mem);
	entity::Handle{Lane} lane = entity::create(&app, (Lane) { });
	entity::Handle{Tray} tray = entity::create(&app, (Tray) { .lane = lane });
	app.set_root(tray);
	@step(&app);

	app.pointer({ .kind = POINTER_DOWN, .x = 5, .y = 5, .button = 1 });
	app.pointer({ .kind = POINTER_MOVE, .x = 70, .y = 10 });
	app.pointer({ .kind = POINTER_UP, .x = 70, .y = 10, .button = 1 });
	app.pointer({ .kind = POINTER_DOWN, .x = 70, .y = 10, .button = 1 });
	app.pointer({ .kind = POINTER_UP, .x = 70, .y = 10, .button = 1 });
	@step(&app);

	test::eq(lane.get(&app)!!.dropped, 9);
	test::eq(lane.get(&app)!!.pressed, 2);
}
