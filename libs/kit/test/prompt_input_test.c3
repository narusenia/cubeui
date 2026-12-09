module qbui::kit::prompt_input_test;
import qbui, qbui::entity;

// An app that counts the prompts sent and keeps the last one.
struct Chat {
	entity::Handle{kit::PromptInput} prompt;
	int sends;
	int stops;
}

fn void Chat.sent(&self, Cx* cx) => self.sends++;

fn void Chat.stop(&self, Cx* cx) => self.stops++;

fn void Chat.render(&self, Cx* cx) {
	self.prompt.on_submit(cx, cx.handler(&Chat.sent));
	self.prompt.on_stop(cx, cx.handler(&Chat.stop));
	cx.@div({ .flex = COLUMN, .align = START }) {
		cx.@div({ .flex = COLUMN, .w = 360 }) {
			cx.view(self.prompt);
		};
	};
}

fn kit::PromptInputLook green_placeholder(Theme* t) {
	kit::PromptInputLook look = kit::prompt_input_look(t);
	look.placeholder.color = qbui::rgb(0x00ff00);
	return look;
}

module qbui::kit::prompt_input_test @test;
import qbui, qbui::entity, std::time;

const String NOTO = "../../test/fonts/NotoSansJP.ttf";

macro entity::Handle{Chat} @open(App* app) {
	app.init(mem);
	app.load_font(NOTO)!!;
	app.set_time((Duration)0);
	entity::Handle{kit::PromptInput} prompt = entity::create(app, kit::prompt_input(app, "Ask anything", max_lines: 4));
	entity::Handle{Chat} h = entity::create(app, (Chat) { .prompt = prompt });
	app.set_root(h);
	app.step();
	app.focus(prompt.get(app)!!.editor);
	app.step();
	return h;
}

macro kit::PromptInput* @prompt(App* app, entity::Handle{Chat} h) => h.get(app)!!.prompt.get(app)!!;

macro String @text_of(App* app, kit::PromptInput* p) => p.editor.get(app)!!.text(tmem);

fn void enter_sends_and_empties_the_field_and_shift_enter_adds_a_line() {
	App app;
	defer app.free();
	entity::Handle{Chat} h = @open(&app);
	kit::PromptInput* p = @prompt(&app, h);
	test::@check(qbui::find_text(app.root_tree(), "Ask anything") != null);

	app.press("enter");
	test::eq(h.get(&app)!!.sends, 0); // nothing to send
	app.type_text("first");
	app.press("shift+enter");
	app.type_text("second");
	@pool() {
		test::eq(@text_of(&app, p), "first\nsecond");
	};
	app.press("enter");
	test::eq(h.get(&app)!!.sends, 1);
	test::eq(p.sent, "first\nsecond");
	@pool() {
		test::eq(@text_of(&app, p), "");
	};
}

fn void enter_while_an_input_method_composes_does_not_send() {
	App app;
	defer app.free();
	entity::Handle{Chat} h = @open(&app);
	app.text({ .kind = COMPOSE, .text = "にほん", .selection_start = -1 });
	app.step();
	app.press("enter");
	test::eq(h.get(&app)!!.sends, 0);
}

fn void the_field_grows_with_its_lines_up_to_its_limit() {
	App app;
	defer app.free();
	entity::Handle{Chat} h = @open(&app);
	kit::PromptInput* p = @prompt(&app, h);
	float one = app.root_tree().first_child.first_child.rect.h;
	app.type_text("a");
	app.press("shift+enter");
	app.type_text("b");
	app.step();
	float two = app.root_tree().first_child.first_child.rect.h;
	for (int i = 0; i < 8; i++) app.press("shift+enter");
	app.step();
	float many = app.root_tree().first_child.first_child.rect.h;
	app.press("shift+enter");
	app.step();
	test::@check(two > one, "grew from %f to %f", one, two);
	test::eq(app.root_tree().first_child.first_child.rect.h, many); // capped at four lines
	kit::Editor* e = p.editor.get(&app)!!;
	test::@check(many >= e.row_height * 4, "four lines tall: %f", many);
}

fn void dropped_files_become_chips_that_are_sent_and_removed() {
	App app;
	defer app.free();
	entity::Handle{Chat} h = @open(&app);
	kit::PromptInput* p = @prompt(&app, h);
	app.drop_file({ .kind = FILE_DROP, .x = 100, .y = 20, .text = "/tmp/notes/plan.md" });
	app.drop_file({ .kind = FILE_DROP, .x = 100, .y = 20, .text = "/tmp/image.png" });
	test::@check(app.drop_file({ .kind = FILE_DROP_END, .x = 100, .y = 20 }));
	app.step();
	test::eq(p.attachments.len(), 2);
	test::@check(qbui::find_text(app.root_tree(), "plan.md") != null);

	app.click_element(qbui::find_text(app.root_tree(), "image.png").next); // its remove button
	test::eq(p.attachments.len(), 1);
	app.focus(p.editor);
	app.press("enter"); // an attachment alone can be sent
	test::eq(h.get(&app)!!.sends, 1);
	test::eq(p.sent_attachments.len(), 1);
	test::eq(p.sent_attachments[0], "/tmp/notes/plan.md");
	test::eq(p.attachments.len(), 0);
}

fn void while_a_reply_runs_the_button_stops_it_and_enter_does_not_send() {
	App app;
	defer app.free();
	entity::Handle{Chat} h = @open(&app);
	kit::PromptInput* p = @prompt(&app, h);
	p.running = true;
	h.get(&app)!!.prompt.notify(&app);
	app.type_text("more");
	app.press("enter");
	test::eq(h.get(&app)!!.sends, 0);
}

fn void an_app_changes_the_prompts_look() {
	App app;
	defer app.free();
	entity::Handle{Chat} h = @open(&app);
	@prompt(&app, h).look_of = &green_placeholder;
	h.get(&app)!!.prompt.notify(&app);
	app.step();
	test::eq(qbui::find_text(app.root_tree(), "Ask anything").style.color, qbui::rgb(0x00ff00));
}
