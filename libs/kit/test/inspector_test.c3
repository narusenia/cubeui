module qbui::kit::inspector_test;
import qbui, qbui::entity, qbui::kit;

// Two groups of rows: one with a keyframe button that counts its presses.
struct Host {
	entity::Handle{kit::PropertyInspector} props;
	int keys;
	int widths;
}

fn void Host.key(&self, Cx* cx) => self.keys++;

fn void Host.width_changed(&self, Cx* cx) => self.widths++;

fn void Host.render(&self, Cx* cx) {
	self.props.on_change(cx, cx.handler(&Host.width_changed));
	kit::@property_inspector(cx, self.props, { .w = 400 }) {
		kit::@property_group(cx, self.props, 0, "Transform") {
			kit::@property_row(cx, self.props, "Position", ON, cx.on_click(&Host.key)) {
				cx.text("12, 34");
			};
			kit::@property_row(cx, self.props, "Rotation", OFF, cx.on_click(&Host.key)) {
				cx.text("0°");
			};
		};
		kit::@property_group(cx, self.props, 1, "Look") {
			kit::@property_row(cx, self.props, "Opacity") {
				cx.text("100%");
			};
		};
	};
}

// The width of the label cell around the label `text`.
fn float label_width(App* app, String text) => qbui::find_text(app.root_tree(), text).parent.rect.w;

module qbui::kit::inspector_test @test;
import qbui, qbui::entity, qbui::kit;

fn void every_row_shares_the_label_width_that_a_drag_changes_and_groups_close() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
	Host host = { .props = entity::create(&app, kit::property_inspector(120)) };
	entity::Handle{Host} h = entity::create(&app, host);
	app.set_root(h);
	app.step(600, 400);
	test::eq(label_width(&app, "Position"), 120f);
	test::eq(label_width(&app, "Opacity"), 120f);

	// drag the line after "Rotation" 30 pixels right, in two moves
	Element* cell = qbui::find_text(app.root_tree(), "Rotation").parent;
	float x = cell.rect.x + cell.rect.w + 3;
	float y = cell.rect.y + cell.rect.h / 2;
	app.pointer({ .kind = POINTER_DOWN, .x = x, .y = y, .button = qbui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_MOVE, .x = x + 10, .y = y });
	app.step(); // the line moves with the width between the moves
	app.pointer({ .kind = POINTER_MOVE, .x = x + 30, .y = y });
	app.pointer({ .kind = POINTER_UP, .x = x + 30, .y = y, .button = qbui::LEFT_BUTTON });
	app.step();
	test::eq(label_width(&app, "Position"), 150f);
	test::eq(label_width(&app, "Rotation"), 150f);
	test::eq(label_width(&app, "Opacity"), 150f);
	test::eq(h.get(&app)!!.widths, 2);

	// a key button, then the first group closed
	Element* value = qbui::find_text(app.root_tree(), "12, 34");
	app.click_element(value.parent.next); // the button after the editor
	app.step();
	test::eq(h.get(&app)!!.keys, 1);
	app.click_element(qbui::find_text(app.root_tree(), "Transform"));
	app.step();
	test::eq(qbui::find_text(app.root_tree(), "Position") == null, true);
	test::@check(qbui::find_text(app.root_tree(), "Opacity") != null, "the other group stays open");
}

fn void any_group_index_closes_and_opens_again() {
	kit::PropertyInspector ins = kit::property_inspector();
	defer ins.free();
	ins.toggle(null, 100);
	ins.toggle(null, 3);
	test::@check(!ins.is_open(100) && !ins.is_open(3) && ins.is_open(4));
	ins.toggle(null, 100);
	test::@check(ins.is_open(100));
}
