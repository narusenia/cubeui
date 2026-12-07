module qbui::kit::confirm_dialog_test;
import qbui, qbui::kit, qbui::entity;

struct Host {
	bool open;
	int confirms, cancels, discards;
}

fn void Host.confirm(&self, Cx* cx) {
	self.confirms++;
	self.open = false;
}

fn void Host.cancel(&self, Cx* cx) {
	self.cancels++;
	self.open = false;
}

fn void Host.discard(&self, Cx* cx) {
	self.discards++;
	self.open = false;
}

fn void Host.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN, .grow = 1 }) {
		if (self.open) {
			kit::confirm_dialog(
				cx,
				{
					.title = "Save changes?",
					.message = "Unsaved edits will be lost.",
					.confirm = "Save",
					.discard = "Discard",
					.on_confirm = cx.on_click(&Host.confirm),
					.on_cancel = cx.on_click(&Host.cancel),
					.on_discard = cx.on_click(&Host.discard),
				}
			);
		}
	};
}

macro void @step(App* app) {
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 600, 400, tmem, &app.fonts);
	};
}

fn Element* find_text(Element* e, String text) {
	if (e.text == text) return e;
	for (Element* c = e.first_child; c; c = c.next) {
		Element* found = find_text(c, text);
		if (found) return found;
	}
	return null;
}

fn void click(App* app, String label) {
	Element* e = find_text(app.root_tree(), label);
	test::@check(e != null, "no %s", label);
	float x = e.rect.x + e.rect.w / 2;
	float y = e.rect.y + e.rect.h / 2;
	app.pointer({ .kind = POINTER_DOWN, .x = x, .y = y, .button = qbui::LEFT_BUTTON, .clicks = 1 });
	app.pointer({ .kind = POINTER_UP, .x = x, .y = y, .button = qbui::LEFT_BUTTON });
	@step(app);
}

fn void reopen(App* app, entity::Handle{Host} host) {
	host.get(app)!!.open = true;
	(void)host.notify(app);
	@step(app);
}

module qbui::kit::confirm_dialog_test @test;
import qbui, qbui::kit, qbui::entity;

fn void a_confirm_dialog_sends_each_buttons_message_and_cancels_on_escape() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
	entity::Handle{Host} host = entity::create(&app, (Host) { .open = true });
	app.set_root(host);
	@step(&app);

	test::@check(find_text(app.root_tree(), "Cancel") != null);
	click(&app, "Save");
	test::eq(host.get(&app)!!.confirms, 1);
	test::@check(!host.get(&app)!!.open);
	reopen(&app, host);
	click(&app, "Discard");
	test::eq(host.get(&app)!!.discards, 1);
	reopen(&app, host);
	app.key({ .kind = KEY_DOWN, .key = ESCAPE });
	@step(&app);
	test::eq(host.get(&app)!!.cancels, 1);
}
