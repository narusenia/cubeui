module qbui::kit::render_cost_test @test;
import qbui, qbui::kit, qbui::entity, std::time;

struct Form {
	entity::Handle{kit::TextField} name;
	entity::Handle{kit::Editor} notes;
	int renders;
	int changes;
}

fn void Form.changed(&self, Cx* cx) => self.changes++;

fn void Form.render(&self, Cx* cx) {
	self.renders++;
	kit::on_change(cx, self.name, cx.on_click(&Form.changed));
	kit::on_change(cx, self.notes, cx.on_click(&Form.changed));
	cx.@div({ .flex = COLUMN, .grow = 1 }) {
		cx.view(self.name);
		cx.view(self.notes);
	};
}

macro entity::Handle{Form} @open(App* app) {
	app.init(mem);
	app.set_time((Duration)0);
	entity::Handle{kit::TextField} name = entity::create(app, kit::text_field("ann"));
	entity::Handle{kit::Editor} notes = entity::create(app, kit::editor("one"));
	entity::Handle{Form} form = entity::create(app, (Form) { .name = name, .notes = notes });
	app.set_root(form);
	app.frame();
	return form;
}

fn void a_caret_blink_renders_the_field_alone() {
	App app;
	defer app.free();
	entity::Handle{Form} form = @open(&app);
	Form* f = form.get(&app)!!;
	app.set_focus(f.name.index, f.name.generation);
	app.frame();
	int before = f.renders;
	ulong renders = app.stats.renders;

	app.set_time(kit::CARET_BLINK);
	app.frame();
	test::@check(f.name.get(&app)!!.caret_hidden);
	test::eq(f.renders, before);
	test::eq(app.stats.renders - renders, 1ul);
}

fn void an_editor_caret_blink_renders_the_editor_alone() {
	App app;
	defer app.free();
	entity::Handle{Form} form = @open(&app);
	Form* f = form.get(&app)!!;
	app.set_focus(f.notes.index, f.notes.generation);
	app.frame();
	int before = f.renders;
	ulong renders = app.stats.renders;

	app.set_time(kit::CARET_BLINK);
	app.frame();
	test::@check(f.notes.get(&app)!!.caret_hidden);
	test::eq(f.renders, before);
	test::eq(app.stats.renders - renders, 1ul);
}

fn void typing_sends_the_change_without_rendering_the_form() {
	App app;
	defer app.free();
	entity::Handle{Form} form = @open(&app);
	Form* f = form.get(&app)!!;
	app.set_focus(f.name.index, f.name.generation);
	app.frame();

	app.text({ .kind = TEXT, .text = "e" });
	app.frame();
	test::eq(f.changes, 1);
	test::eq(f.name.get(&app)!!.text(), "anne");
}
