module editor;
import qbui, qbui::kit, qbui::entity, std::io, std::io::file;

const String SAMPLE = `// Click to place the caret; Alt-click adds one.
// Cmd+Alt+Up and Down add carets above and below (Ctrl+Alt elsewhere); Escape keeps one.
fn int main() {
	io::printn("hello");
	return 0;
}
`;

// Monospace fonts tried in order: macOS, Linux, Windows.
const String[*] MONOSPACE = { "Menlo", "DejaVu Sans Mono", "Consolas" };

fn int main(String[] args) {
	App app;
	app.init(mem);
	defer app.free();

	FontId mono = 0;
	foreach (name : MONOSPACE) {
		if (try id = app.add_system_font(name)) {
			mono = id;
			break;
		}
	}
	String text = SAMPLE;
	if (args.len > 1) {
		char[]? data = file::load(mem, args[1]);
		if (catch err = data) {
			io::eprintfn("cannot read %s: %s", args[1], err);
			return 1;
		}
		text = (String)data;
	}

	entity::Handle{kit::Editor} editor = entity::create(&app, kit::editor(mem, text, mono, 13));
	if (args.len > 1) free(text);
	if (catch app.open_window({ .title = "editor", .width = 720, .height = 480 }, editor)) return 1;
	app.run();
	return 0;
}
