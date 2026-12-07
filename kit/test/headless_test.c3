module qbui::kit::headless_test;
import qbui, qbui::kit::headless;

// A slider skin of the app's own: one box per step, still moved by the kit's keys.
fn void dots(headless::Slider* self, Cx* cx) {
	headless::@slider_track(cx, self, { .h = 10 } ; float at) {
		cx.box({ .w = 10, .h = 10, .x = at });
	};
}

module qbui::kit::headless_test @test;
import qbui, qbui::kit::headless, qbui::entity;

// Controls in the app's own look: plain boxes with the kit's behavior.
struct Plain {
	int pressed;
	bool on;
	usz size;
}

fn void Plain.press(&self, Cx* cx) => self.pressed++;

fn void Plain.flip(&self, Cx* cx) => self.on = !self.on;

fn void Plain.choose(&self, Cx* cx, usz index) => self.size = index;

fn void Plain.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN }) {
		headless::@button(cx, { .w = 20, .h = 20 }, cx.on_click(&Plain.press)) {
		};
		headless::@toggle(cx, { .w = 20, .h = 20 }, self.on, cx.on_click(&Plain.flip) ; bool on) {
			cx.box({ .w = 10, .h = 10, .bg = on ? qbui::rgb(0xff0000) : { } });
		};
		for (usz i = 0; i < 3; i++) {
			headless::@radio(cx, { .w = 20, .h = 20 }, i, 3, self.size, &Plain.choose ; bool chosen) {
			};
		}
	};
}

macro void @key(App* app, Key key) {
	app.key({ .kind = KEY_DOWN, .key = key });
	app.key({ .kind = KEY_UP, .key = key });
	app.frame();
}

fn void headless_controls_answer_keys_and_clicks_in_any_look() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Plain} h = entity::create(&app, (Plain) { });
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 100, 200, tmem);
	};
	Plain* p = h.get(&app)!!;

	app.pointer({ .kind = POINTER_DOWN, .x = 5, .y = 5, .button = qbui::LEFT_BUTTON, .clicks = 1 });
	app.pointer({ .kind = POINTER_UP, .x = 5, .y = 5, .button = qbui::LEFT_BUTTON, .clicks = 1 });
	app.frame();
	test::eq(p.pressed, 1);
	@key(&app, TAB); // the button has the focus after the press; Tab goes to the toggle
	@key(&app, SPACE);
	test::@check(p.on, "space flips the toggle");
	@key(&app, TAB);
	@key(&app, DOWN);
	@key(&app, DOWN);
	test::eq(p.size, (usz)2);
	@key(&app, DOWN); // wraps around
	test::eq(p.size, (usz)0);
}

fn void a_slider_with_a_skin_of_its_own_keeps_its_behavior() {
	App app;
	app.init(mem);
	defer app.free();
	headless::Slider s = headless::slider(0, 0, 10, 1, width: 110);
	s.skin = &headless_test::dots;
	s.thumb = 10; // the boxes are 10 wide
	entity::Handle{headless::Slider} h = entity::create(&app, s);
	app.frame();
	app.set_focus(h.index, h.generation);
	@key(&app, RIGHT);
	@key(&app, END);
	test::eq(h.get(&app)!!.value, 10f);
	@pool() {
		qbui::layout(app.root_tree(), 200, 100, tmem);
	};
	test::eq(app.root_tree().first_child.rect.x, 100f); // the thumb at the end of the track: 110 - 10
}

fn void list_boxes_and_selects_keep_an_icon_per_item_until_their_items_change() {
	Icon[] icons = { qbui::icon(Lucide.FILE), qbui::icon(Lucide.FOLDER) };
	headless::ListBox list = headless::list_box({ "a", "b" }, icons: icons);
	defer list.free();
	test::eq(list.icon_at(1).svg, Lucide.FOLDER.svg);
	test::@check(list.icon_at(2).is_empty());
	list.set_items({ "c" });
	test::@check(list.icon_at(0).is_empty());

	headless::Select select = headless::select({ "x" }, icons: icons[:1]);
	defer select.free();
	test::eq(select.icon_at(0).svg, Lucide.FILE.svg);
}
