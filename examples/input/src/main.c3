module input;
import qbui, qbui::kit;

alias FieldHandle = entity::Handle{kit::TextField};

struct Form {
	FieldHandle name, note;
}

fn void Form.render(&self, Cx* cx) {
	Theme* theme = cx.theme();
	cx.@div({ .flex = COLUMN, .gap = theme.space, .p = theme.space * 3, .grow = 1 }) {
		cx.text("Name", { .color = theme.muted });
		cx.view(self.name);
		// reading the field here renders the form again whenever the field changes
		String name = self.name.get(cx)!!.content();
		cx.text(name.len ? string::tformat("Hello, %s!", name) : "Type your name above");
		cx.text("Note (try a Japanese input method)", { .color = theme.muted });
		cx.view(self.note);
	};
}

fn int main() {
	App app;
	app.init(mem);
	defer app.free();
	FieldHandle name = entity::create(&app, kit::text_field(mem, "", "Your name"));
	FieldHandle note = entity::create(&app, kit::text_field(mem, "こんにちは"));
	if (catch app.open_window(
		{ .title = "input", .width = 480, .height = 240 },
		(Form) { .name = name, .note = note }
	)) return 1;
	app.run();
	return 0;
}
