module qbui::popup_test @test;
import qbui, qbui::entity, flex, std::math, std::collections::list;

enum PopupMsg {
	CLOSE,
	CLICK,
}

// A 200 x 100 window; a 40 x 20 anchor at `anchor_y` holds a 60 x 30 popup, and a button fills the window under it.
struct Menu {
	float anchor_y;
	PopupSide side;
	bool open;
	int closed;
	int clicked;
	int pressed;
}

fn void Menu.press(&self, Cx* cx, PointerEvent event) => self.pressed++;

fn void Menu.update(&self, Cx* cx, PopupMsg msg) {
	switch (msg) {
		case CLOSE:
			self.open = false;
			self.closed++;
		case CLICK: self.clicked++;
	}
}

fn void Menu.render(&self, Cx* cx) {
	entity::Handle{Menu} me = entity::current(cx);
	cx.@div({ .flex = COLUMN, .align = START }) {
		cx.@div({ .w = 40, .h = 20, .y = self.anchor_y, .overlay = true }) {
			if (self.open) {
				cx.@popup(
					{ .side = self.side, .gap = 2 },
					{ .bg = qbui::rgb(0xffffff) },
					cx.on_dismiss(me, PopupMsg.CLOSE)
				) {
					cx.box({ .w = 60, .h = 30 }, cx.on_click(me, PopupMsg.CLICK));
				};
			}
		};
		cx.box(
			{ .w = 200, .h = 100, .bg = qbui::rgb(0x336699) },
			cx.on_click(me, PopupMsg.CLICK),
			cx.on_pointer_down(&Menu.press)
		);
	};
}

macro Element* @popup_of(App* app) => app.root_tree().first_child.first_child;

macro Menu* @open(App* app, float anchor_y, PopupSide side = BELOW) {
	app.init(mem);
	entity::Handle{Menu} h = entity::create(app, { .anchor_y = anchor_y, .side = side, .open = true });
	@step(app);
	return h.get(app)!!;
}

macro void @step(App* app) {
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 200, 100, tmem);
	};
}

fn void a_popup_takes_its_content_size_under_its_anchor() {
	App app;
	defer app.free();
	@open(&app, 10);

	flex::Rect r = @popup_of(&app).rect;
	test::eq(r.x, 0f);
	test::eq(r.y, 32f); // under the anchor at 10..30, 2 apart
	test::eq(r.w, 60f);
	test::eq(r.h, 30f);
	// it takes no room: the button still starts at the top
	test::eq(app.root_tree().first_child.next.rect.y, 0f);
}

fn void a_popup_flips_above_its_anchor_near_the_bottom_edge() {
	App app;
	defer app.free();
	@open(&app, 70);

	test::eq(@popup_of(&app).rect.y, 70f - 2 - 30);
}

fn void a_popup_beside_its_anchor_stays_inside_the_window() {
	App app;
	defer app.free();
	@open(&app, 90, RIGHT);

	flex::Rect r = @popup_of(&app).rect;
	test::eq(r.x, 42f);
	test::eq(r.y, 70f); // moved up from 90 so it fits
}

fn void the_popup_is_hit_and_drawn_above_the_tree() {
	App app;
	defer app.free();
	Menu* menu = @open(&app, 10);

	app.pointer({ .kind = POINTER_DOWN, .x = 5, .y = 40, .button = qbui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_UP, .x = 5, .y = 40, .button = qbui::LEFT_BUTTON });
	@step(&app);
	test::eq(menu.clicked, 1);
	test::eq(menu.closed, 0);

	@pool() {
		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(app.root_tree(), &quads);
		test::eq(quads[^1].bounds[1], 32f); // the popup's background comes last
	};
}

fn void a_popup_fades_with_its_ancestors() {
	App app;
	defer app.free();
	@open(&app, 10);
	app.root_tree().first_child.style.fade = 0.5; // the anchor

	@pool() {
		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(app.root_tree(), &quads);
		test::@check(math::abs(quads[^1].background[3] - 0.5f) < 0.01f, "%s", quads[^1].background[3]);
	};
}

fn void a_press_outside_or_escape_dismisses_the_popup() {
	App app;
	defer app.free();
	Menu* menu = @open(&app, 10);

	app.pointer({ .kind = POINTER_DOWN, .x = 150, .y = 80, .button = qbui::LEFT_BUTTON });
	@step(&app);
	test::eq(menu.closed, 1);
	test::eq(menu.open, false);

	menu.open = true;
	app.entities.slots[0].dirty = true;
	@step(&app);
	app.key({ .kind = KEY_DOWN, .key = ESCAPE });
	@step(&app);
	test::eq(menu.closed, 2);
}

fn void a_press_that_dismisses_a_popup_does_not_click() {
	App app;
	defer app.free();
	Menu* menu = @open(&app, 10);

	app.pointer({ .kind = POINTER_DOWN, .x = 150, .y = 80, .button = qbui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_UP, .x = 150, .y = 80, .button = qbui::LEFT_BUTTON });
	@step(&app);
	test::eq(menu.closed, 1);
	test::eq(menu.clicked, 0);
	test::eq(menu.pressed, 0); // nor reaches pointer handlers under it

	app.pointer({ .kind = POINTER_DOWN, .x = 150, .y = 80, .button = qbui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_UP, .x = 150, .y = 80, .button = qbui::LEFT_BUTTON });
	@step(&app);
	test::eq(menu.clicked, 1); // with no popup open, the press clicks
}

struct Scrolled {
	Scroll list;
}

fn void Scrolled.render(&self, Cx* cx) {
	cx.@div({ .align = START }) {
		cx.@div({ .w = 40, .h = 20 }) {
			cx.@popup({ }, { .h = 30, .w = 40, .scroll = &self.list, .flex = COLUMN }) {
				cx.box({ .h = 100 });
			};
		};
	};
}

fn void a_scroll_region_in_a_popup_keeps_its_position() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Scrolled} h = entity::create(&app, { });
	@step(&app);
	Scrolled* s = h.get(&app)!!;
	s.list.y = 20;
	s.list.resized = false;
	(void)h.notify(&app);
	@step(&app);
	test::eq(s.list.y, 20);
	test::eq(s.list.max_y, 70);
	test::@check(!s.list.resized, "laid out once, at its own size");
}

struct Pointed {
	int unused;
}

fn void Pointed.render(&self, Cx* cx) {
	cx.@div({ .align = START }) {
		cx.@popup({ .x = 120, .y = 40, .w = 1, .h = 1 }) {
			cx.box({ .w = 40, .h = 30 });
		};
		cx.@div({ .w = 100, .h = 10 }) {
			cx.@popup({ .x = 30, .y = 50 }) {
				// a point below the element
				cx.box({ .w = 40, .h = 30 });
			};
		};
	};
}

fn void a_popup_goes_under_an_anchor_box_inside_its_element() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Pointed} h = entity::create(&app, (Pointed) { });
	app.set_root(h);
	@step(&app);
	Element* popup = app.root_tree().first_child;
	test::eq(popup.rect.x, 120);
	test::eq(popup.rect.y, 41);
	Element* below = popup.next.first_child;
	test::eq(below.rect.x, 30);
	test::eq(below.rect.y, 50);
}

struct Cornered {
	int unused;
}

fn void Cornered.render(&self, Cx* cx) {
	cx.@div({ .w = 50, .h = 10 }) {
		cx.@popup({ .side = INSIDE, .in_window = true, .gap = 8, .align = { 1, 1 } }) {
			cx.box({ .w = 40, .h = 30 });
		};
		cx.@popup({ .side = INSIDE, .in_window = true, .gap = 8, .align = { 0.5f, 0 } }) {
			cx.box({ .w = 40, .h = 30 });
		};
	};
}

fn void a_popup_inside_the_window_goes_to_a_corner_or_the_middle_of_an_edge() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Cornered} h = entity::create(&app, (Cornered) { });
	app.set_root(h);
	@step(&app); // a 200 x 100 window
	Element* corner = app.root_tree().first_child;
	test::eq(corner.rect.x, 152); // 200 - 8 - 40
	test::eq(corner.rect.y, 62); // 100 - 8 - 30
	Element* top = corner.next;
	test::eq(top.rect.x, 80);
	test::eq(top.rect.y, 8);
}

struct Behind {
	Scroll page;
}

fn void Behind.render(&self, Cx* cx) {
	cx.@div({ .align = START }) {
		cx.@div({ .w = 100, .h = 60, .scroll = &self.page, .flex = COLUMN }) {
			cx.@div({ .w = 40, .h = 10 }) {
				cx.@popup({ }) {
					cx.box({ .w = 60, .h = 30 });
				};
			};
			cx.box({ .h = 300 });
		};
	};
}

fn void the_wheel_over_a_popup_leaves_the_region_behind_it() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Behind} h = entity::create(&app, (Behind) { });
	@step(&app);
	@step(&app);
	app.scroll({ .kind = SCROLL, .x = 20, .y = 20, .dy = 40 });
	@step(&app);
	test::eq(h.get(&app)!!.page.y, 0f);
	app.scroll({ .kind = SCROLL, .x = 80, .y = 50, .dy = 40 });
	@step(&app);
	test::@check(h.get(&app)!!.page.y > 0, "outside the popup the region scrolls");
}

struct Field {
	bool open;
}

fn void Field.close(&self, Cx* cx) => self.open = false;

fn void Field.render(&self, Cx* cx) {
	cx.@div({ .align = START, .flex = ROW }) {
		cx.box({ .w = 40, .h = 20, .focusable = true });
		if (self.open) {
			cx.@div({ .w = 40, .h = 20 }) {
				cx.@popup({ }, { }, cx.on_dismiss(&Field.close)) {
					cx.box({ .w = 40, .h = 20 });
				};
			};
		}
	};
}

fn void a_press_that_closes_a_popup_leaves_the_focus() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Field} h = entity::create(&app, (Field) { .open = true });
	@step(&app);
	app.pointer({ .kind = POINTER_DOWN, .x = 5, .y = 5, .button = qbui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_UP, .x = 5, .y = 5, .button = qbui::LEFT_BUTTON });
	@step(&app);
	test::@check(!h.get(&app)!!.open, "the popup closed");
	test::eq(app.focused_entity(), -1);
}
