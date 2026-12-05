module input;
import cubeui, std::io;

alias FieldHandle = entity::Handle{TextField};

struct Form {
	FieldHandle name, note;
}

fn void Form.render(&self, Cx* cx) {
	Theme* theme = cx.theme();
	cx.@div({ .flex = COLUMN, .gap = theme.space, .p = theme.space * 3, .grow = 1, .bg = theme.background }) {
		cx.text("Name", { .color = theme.muted });
		cx.view(self.name);
		// reading the field here renders the form again whenever the field changes
		String name = self.name.get(cx)!!.content();
		cx.text(name.len ? string::tformat("Hello, %s!", name) : "Type your name above");
		cx.text("Note (try a Japanese input method)", { .color = theme.muted });
		cx.view(self.note);
	};
}

const String FONT = "assets/fonts/NotoSansJP.ttf"; // from the repository root, where `c3ro run` is started

fn int main() {
	App app;
	app.init(mem);
	defer app.free();
	if (catch app.load_font(FONT)) {
		io::eprintfn("cannot load %s; run `mise run fonts` first", FONT);
		return 1;
	}

	FieldHandle name = entity::create(&app, cubeui::text_field(mem, "", "Your name"));
	FieldHandle note = entity::create(&app, cubeui::text_field(mem, "こんにちは"));
	entity::Handle{Form} root = entity::create(&app, (Form) { .name = name, .note = note });
	if (catch app.open_window({ .title = "input", .width = 480, .height = 240 }, root)) return 1;
	app.follow_system_theme(); // LIGHT or DARK, as the system appearance asks
	app.run();
	return 0;
}
