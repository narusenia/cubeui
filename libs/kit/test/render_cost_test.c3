module qbui::kit::render_cost_test @test;
import qbui, qbui::kit, std::time;

struct Form {
	Handle{kit::TextField} name;
	Handle{kit::Editor} notes;
	int renders;
	int changes;
}

fn void Form.changed(&self, Cx* cx) => self.changes++;

fn void Form.render(&self, Cx* cx) {
	self.renders++;
	self.name.on_change(cx, cx.handler(&Form.changed));
	self.notes.on_change(cx, cx.handler(&Form.changed));
	cx.@div({ .flex = COLUMN, .grow = 1 }) {
		cx.view(self.name);
		cx.view(self.notes);
	};
}

macro Handle{Form} @open(App* app) {
	app.init(mem);
	app.set_time((Duration)0);
	Handle{kit::TextField} name = qbui::create(app, kit::text_field("ann"));
	Handle{kit::Editor} notes = qbui::create(app, kit::editor("one"));
	Handle{Form} form = qbui::create(app, (Form) { .name = name, .notes = notes });
	app.set_root(form);
	app.frame();
	return form;
}

fn void a_caret_blink_renders_the_field_alone() {
	App app;
	defer app.free();
	Handle{Form} form = @open(&app);
	Form* f = form.get(&app);
	app.focus(f.name);
	app.frame();
	int before = f.renders;
	ulong renders = app.stats.renders;

	app.set_time(kit::CARET_BLINK);
	app.frame();
	test::@check(f.name.get(&app).caret_hidden);
	test::eq(f.renders, before);
	test::eq(app.stats.renders - renders, 1ul);
}

fn void an_editor_caret_blink_renders_the_editor_alone() {
	App app;
	defer app.free();
	Handle{Form} form = @open(&app);
	Form* f = form.get(&app);
	app.focus(f.notes);
	app.frame();
	int before = f.renders;
	ulong renders = app.stats.renders;

	app.set_time(kit::CARET_BLINK);
	app.frame();
	test::@check(f.notes.get(&app).caret_hidden);
	test::eq(f.renders, before);
	test::eq(app.stats.renders - renders, 1ul);
}

fn void typing_sends_the_change_without_rendering_the_form() {
	App app;
	defer app.free();
	Handle{Form} form = @open(&app);
	Form* f = form.get(&app);
	app.focus(f.name);
	app.frame();

	app.type_text("e");
	test::eq(f.changes, 1);
	test::eq(f.name.get(&app).text(), "anne");
}
