module qbui::kit::confirm_dialog_test;
import qbui, qbui::kit, qbui::entity;

struct Host {
	bool open;
	int confirms, cancels, discards;
	bool own_look;
}

fn kit::DialogLook red_title(Theme* t) {
	kit::DialogLook look = kit::dialog_look(t);
	look.title.color = qbui::rgb(0xff0000);
	return look;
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
					.look_of = self.own_look ? &red_title : null,
				}
			);
		}
	};
}

fn void reopen(App* app, entity::Handle{Host} host) {
	host.get(app)!!.open = true;
	host.notify(app);
	app.step();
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
	app.step(600, 400);

	test::@check(qbui::find_text(app.root_tree(), "Cancel") != null);
	app.click_element(qbui::find_text(app.root_tree(), "Save"));
	test::eq(host.get(&app)!!.confirms, 1);
	test::@check(!host.get(&app)!!.open);
	reopen(&app, host);
	app.click_element(qbui::find_text(app.root_tree(), "Discard"));
	test::eq(host.get(&app)!!.discards, 1);
	reopen(&app, host);
	app.press("escape");
	test::eq(host.get(&app)!!.cancels, 1);
}

fn void an_app_draws_a_dialog_in_a_look_of_its_own_and_enter_confirms_it() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
	entity::Handle{Host} host = entity::create(&app, (Host) { .open = true, .own_look = true });
	app.set_root(host);
	app.step(600, 400);
	Element* title = qbui::find_text(app.root_tree(), "Save changes?");
	test::eq(title.style.color, qbui::rgb(0xff0000));

	app.press("enter"); // nothing has the focus: Enter confirms
	test::eq(host.get(&app)!!.confirms, 1);
}
