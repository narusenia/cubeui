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

// The window: the menus, drawn by the kit where the OS has no menu bar, over the editor.
struct Main {
	entity::Handle{kit::Editor} editor;
	entity::Handle{kit::MenuBar} bar;
}

fn void Main.edit(&self, Cx* cx, kit::EditorAction action) {
	self.editor.get(cx)!!.act(cx, action);
	(void)self.editor.notify(cx);
}

fn void Main.toggle_wrap(&self, Cx* cx) {
	kit::Editor* e = self.editor.get(cx)!!;
	e.wrap = !e.wrap;
	(void)self.editor.notify(cx);
}

fn void Main.context_menu(&self, Cx* cx) {
	cx.show_menu(
		{
			{ .label = "Cut", .on = cx.on_click(&Main.edit, kit::EditorAction.CUT) },
			{ .label = "Copy", .on = cx.on_click(&Main.edit, kit::EditorAction.COPY) },
			{ .label = "Paste", .on = cx.on_click(&Main.edit, kit::EditorAction.PASTE) },
		},
		cx.app.window.pointer_x,
		cx.app.window.pointer_y
	);
}

fn void Main.render(&self, Cx* cx) {
	MenuItem[] edit = {
		{ .label = "Undo", .keys = "primary+z", .on = cx.on_click(&Main.edit, kit::EditorAction.UNDO) },
		{ .label = "Redo", .keys = "primary+shift+z", .on = cx.on_click(&Main.edit, kit::EditorAction.REDO) },
		{ },
		{ .label = "Cut", .keys = "primary+x", .on = cx.on_click(&Main.edit, kit::EditorAction.CUT) },
		{ .label = "Copy", .keys = "primary+c", .on = cx.on_click(&Main.edit, kit::EditorAction.COPY) },
		{ .label = "Paste", .keys = "primary+v", .on = cx.on_click(&Main.edit, kit::EditorAction.PASTE) },
		{ .label = "Select All", .keys = "primary+a", .on = cx.on_click(&Main.edit, kit::EditorAction.SELECT_ALL) },
	};
	MenuItem[] view = { { .label = "Wrap Lines", .on = cx.on_click(&Main.toggle_wrap) } };
	cx.set_menu_bar({ { .label = "Edit", .items = edit }, { .label = "View", .items = view } });
	cx.@div({ .flex = COLUMN, .grow = 1 }) {
		cx.view(self.bar);
		cx.@div({ .flex = COLUMN, .grow = 1 }, cx.on_right_click(&Main.context_menu)) {
			cx.view(self.editor);
		};
	};
}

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
	Main main = { .editor = editor, .bar = entity::create(&app, kit::menu_bar()) };
	if (catch app.open_window({ .title = "editor", .width = 720, .height = 480 }, main)) return 1;
	app.run();
	return 0;
}
