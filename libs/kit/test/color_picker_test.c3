module qbui::kit::color_picker_test;
import qbui, qbui::entity, qbui::kit;

// A color picker 100 pixels square over a gradient editor 200 pixels wide.
struct Host {
	entity::Handle{kit::ColorPicker} picker;
	entity::Handle{kit::GradientEditor} gradient;
	int changes;
}

fn void Host.changed(&self, Cx* cx) => self.changes++;

fn void Host.render(&self, Cx* cx) {
	self.picker.on_change(cx, cx.handler(&Host.changed));
	self.gradient.on_change(cx, cx.handler(&Host.changed));
	cx.@div({ .flex = COLUMN, .align = START }) {
		cx.view(self.picker);
		cx.view(self.gradient);
	};
}

// The first element in the tree with an element `w` by `h` pixels.
fn Element* find_size(Element* e, float w, float h) {
	if (e.rect.w == w && e.rect.h == h) return e;
	for (Element* c = e.first_child; c; c = c.next) {
		Element* found = find_size(c, w, h);
		if (found) return found;
	}
	return null;
}

module qbui::kit::color_picker_test @test;
import qbui, qbui::entity, qbui::kit, qbui::kit::headless;

macro void @drag(App* app, float x0, float y0, float x1, float y1) {
	app.pointer({ .kind = POINTER_DOWN, .x = x0, .y = y0, .button = qbui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_MOVE, .x = x1, .y = y1 });
	app.pointer({ .kind = POINTER_UP, .x = x1, .y = y1, .button = qbui::LEFT_BUTTON });
	app.step();
}

fn void drags_on_the_square_and_strips_set_the_color_that_the_hex_field_and_scrubbers_show() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
	Gradient g = qbui::linear_gradient(90, { { { 0, 0, 0, 255 }, 0 }, { { 255, 255, 255, 255 }, 1 } });
	Host host = {
		.picker = entity::create(&app, kit::color_picker(&app, { 255, 0, 0, 255 }, size: 100)),
		.gradient = entity::create(&app, kit::gradient_editor(g, width: 200)),
	};
	entity::Handle{Host} h = entity::create(&app, host);
	app.set_root(h);
	app.step(600, 600);
	kit::ColorPicker* p = host.picker.get(&app)!!;
	Element* square = find_size(app.root_tree(), 100, 100);
	Element* hue = find_size(app.root_tree(), 100, kit::STRIP_H);

	// half saturation and three quarters value, then a hue a third of the way: green
	@drag(&app, square.rect.x + 10, square.rect.y + 10, square.rect.x + 50, square.rect.y + 25);
	@drag(&app, hue.rect.x + 5, hue.rect.y + 5, hue.rect.x + 100.0f / 3, hue.rect.y + 5);
	Color c = p.color();
	test::eq(c, (headless::Hsva) { 120, 0.5, 0.75, 1 }.color());
	test::eq(c, (Color) { 96, 191, 96, 255 });
	test::eq(p.hex.get(&app)!!.text(), "#60bf60");
	kit::Scrubber* channels = p.channels.get(&app)!!;
	test::eq(channels.value(1), 191.0);
	test::eq(channels.value(3), 255.0);
	test::eq(h.get(&app)!!.changes, 6); // a press, a move and a release of each drag

	p.set(&app, { 18, 52, 86, 128 });
	test::eq(p.hex.get(&app)!!.text(), "#12345680");
}

fn void stops_are_added_by_a_click_moved_by_a_drag_and_removed_off_the_strip_or_by_delete() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
	Gradient g = qbui::linear_gradient(90, { { { 0, 0, 0, 255 }, 0 }, { { 255, 255, 255, 255 }, 1 } });
	Host host = {
		.picker = entity::create(&app, kit::color_picker(&app, { 255, 0, 0, 255 }, size: 100)),
		.gradient = entity::create(&app, kit::gradient_editor(g, width: 200)),
	};
	entity::Handle{Host} h = entity::create(&app, host);
	app.set_root(h);
	app.step(600, 600);
	kit::GradientEditor* ge = host.gradient.get(&app)!!;
	Element* strip = find_size(app.root_tree(), 198, kit::GRADIENT_STRIP_H);
	test::@check(strip != null, "the strip");
	float x = strip.rect.x;
	float y = strip.rect.y + 10;

	app.click(x + 99, y); // a stop in the middle of the 198 pixels, gray
	app.step();
	test::eq(ge.gradient.count, 3);
	test::eq(ge.selected, 1);
	test::eq(ge.color(), (Color) { 128, 128, 128, 255 });

	@drag(&app, x + 99, y, x + 180, y); // moved toward the end, still before the white stop
	test::eq(ge.selected, 1);
	test::@check(
		ge.gradient.stops[1].at > 0.85f && ge.gradient.stops[1].at < 0.95f,
		"moved to %f",
		ge.gradient.stops[1].at
	);

	@drag(&app, x + 180, y, x + 180, y + 200); // off the strip
	test::eq(ge.gradient.count, 2);

	app.click(x + 50, y);
	app.step();
	test::eq(ge.gradient.count, 3);
	app.press("delete");
	app.step();
	test::eq(ge.gradient.count, 2);
	app.press("delete"); // two stay
	app.step();
	test::eq(ge.gradient.count, 2);
}
