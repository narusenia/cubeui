module agent_chat::chat_test @test;
import agent_chat, qbui, qbui::kit, qbui::entity, std::time;

macro entity::Handle{Chat} @open(App* app) {
	app.init(mem);
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
	app.set_time((Duration)0);
	entity::Handle{Chat} h = entity::create{Chat}(app, agent_chat::new_chat(app));
	app.set_root(h);
	app.step(720, 760);
	app.focus(h.get(app)!!.prompt.get(app)!!.editor);
	app.step();
	return h;
}

macro void @run_for(App* app, Duration from, Duration until) {
	for (Duration at = from; at <= until; at += 10 * time::MS) {
		app.set_time(at);
		app.step();
	}
}

fn void a_prompt_gets_a_reply_that_thinks_reads_and_streams_to_its_end() {
	App app;
	defer app.free();
	entity::Handle{Chat} h = @open(&app);
	app.type_text("What is qbui?");
	app.press("enter");
	Chat* chat = h.get(&app)!!;
	test::eq(chat.messages.len(), 2);
	test::@check(qbui::find_text(app.root_tree(), "Thinking…") != null);
	test::@check(chat.prompt.get(&app)!!.running);

	@run_for(&app, (Duration)0, agent_chat::THINK_TIME + 100 * time::MS);
	test::eq(chat.reply().stage, Stage.READING);
	test::@check(qbui::find_text(app.root_tree(), "read_file") != null);

	@run_for(&app, agent_chat::THINK_TIME + 110 * time::MS, 8 * time::SEC);
	test::eq(chat.reply().stage, Stage.FINISHED);
	test::eq(chat.reply().doc.source.str_view(), agent_chat::REPLY);
	test::@check(qbui::find_text(app.root_tree(), "What this chat uses") != null, "drawn as Markdown");
	test::@check(!chat.prompt.get(&app)!!.running);
	kit::Transcript* t = chat.transcript.get(&app)!!;
	test::@check(t.following);
	test::eq(t.scroll.y, t.scroll.max_y);
}

fn void stop_ends_the_reply_where_it_is() {
	App app;
	defer app.free();
	entity::Handle{Chat} h = @open(&app);
	app.type_text("Tell me more");
	app.press("enter");
	@run_for(&app, (Duration)0, agent_chat::THINK_TIME + agent_chat::TOOL_TIME + 200 * time::MS);
	Chat* chat = h.get(&app)!!;
	test::eq(chat.reply().stage, Stage.WRITING);
	sz shown = chat.reply().doc.source.len();
	test::@check(shown > 0 && shown < agent_chat::REPLY.len);

	Cx cx = { .app = &app, .entity = chat.prompt.index };
	chat.prompt.get(&app)!!.stop(&cx); // as its stop button does
	app.step();
	@run_for(&app, 3 * time::SEC, 3500 * time::MS);
	test::eq(chat.reply().stage, Stage.FINISHED);
	test::eq(chat.reply().doc.source.len(), shown);
}

fn void the_chat_renders_in_both_themes() {
	App app;
	defer app.free();
	entity::Handle{Chat} h = @open(&app);
	app.type_text("Hello");
	app.press("enter");
	@run_for(&app, (Duration)0, 3 * time::SEC);
	foreach (Theme theme : { qbui::LIGHT, qbui::DARK }) {
		app.set_theme(theme);
		@pool() {
			test::eq(app.render_offscreen(720, 760, 1, tmem)!!.len, 720 * 760 * 4);
		};
	}
}

fn void the_agent_proposes_an_edit_that_waits_until_each_change_is_decided() {
	App app;
	defer app.free();
	entity::Handle{Chat} h = @open(&app);
	app.type_text("Add yourself to the README");
	app.press("enter");
	@run_for(&app, (Duration)0, 8 * time::SEC);
	Chat* chat = h.get(&app)!!;
	kit::DiffView* edit = chat.reply().edit.get(&app)!!;
	test::eq(edit.diff.hunks.len(), 2);
	test::eq(agent_chat::edit_state(edit), kit::ToolState.WAITING);
	test::@check(qbui::find_text(app.root_tree(), "edit_file") != null);

	app.click_element(qbui::find_text(app.root_tree(), "Accept"));
	@run_for(&app, 8 * time::SEC, 9 * time::SEC); // the card settles and the transcript follows it
	test::eq(agent_chat::edit_state(edit), kit::ToolState.WAITING);
	app.click_element(qbui::find_text(app.root_tree(), "Reject"));
	app.step();
	test::eq(agent_chat::edit_state(edit), kit::ToolState.DONE);
	@pool() {
		test::eq(
			edit.diff.merged(tmem),
			agent_chat::EDIT_BEFORE.replace(tmem, "C3.\n", "C3, in the spirit of gpui.\n")
		);
	};
}
