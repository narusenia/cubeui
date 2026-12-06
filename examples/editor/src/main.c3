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
	String path; // the file being edited, in mem; empty = not saved yet
	bool asking; // the window was asked to close with unsaved changes
}

fn void Main.free(&self) => self.path.free(mem);

fn void Main.open(&self, Cx* cx) {
	@pool() {
		String[] paths = cx.choose_files({ .title = "Open" }, tmem);
		if (!paths.len) return;
		char[]? data = file::load_temp(paths[0]);
		if (catch err = data) {
			io::eprintfn("cannot read %s: %s", paths[0], err);
			return;
		}
		self.editor.get(cx)!!.set_text((String)data);
		self.set_path(paths[0]);
	};
	(void)self.editor.notify(cx);
}

// Write the text to its file, asking for one first when there is none; false when nothing was written.
fn bool Main.write(&self, Cx* cx, bool ask) {
	kit::Editor* e = self.editor.get(cx)!!;
	@pool() {
		if (ask || !self.path.len) {
			String[] paths = cx.choose_files({ .kind = SAVE, .title = "Save", .name = name_of(self.path) }, tmem);
			if (!paths.len) return false;
			self.set_path(paths[0]);
		}
		if (catch err = file::save(self.path, e.text(tmem))) {
			io::eprintfn("cannot write %s: %s", self.path, err);
			return false;
		}
	};
	e.mark_saved();
	return true;
}

fn void Main.save(&self, Cx* cx) => (void)self.write(cx, false);

fn void Main.save_as(&self, Cx* cx) => (void)self.write(cx, true);

fn void Main.set_path(&self, String path) {
	self.path.free(mem);
	self.path = path.copy(mem);
}

// The close button or quitting, with unsaved changes: ask in a bar above the text.
fn void Main.ask_close(&self, Cx* cx) => self.asking = true;

fn void Main.save_and_close(&self, Cx* cx) {
	if (self.write(cx, false)) cx.close_window();
}

fn void Main.close_anyway(&self, Cx* cx) => cx.close_window();

fn void Main.keep_open(&self, Cx* cx) => self.asking = false;

// The file name of `path`, for the title; "untitled" when there is none.
fn String name_of(String path) {
	if (!path.len) return "untitled";
	foreach_r (i, c : path) {
		if (c == '/' || c == '\\') return path[i + 1..];
	}
	return path;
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
	kit::Editor* e = self.editor.get(cx)!!; // read, so that edits render the title and the guard again
	bool modified = e.modified();
	cx.set_title(name_of(self.path));
	cx.set_edited(modified);
	cx.guard_close(modified ? cx.on_click(&Main.ask_close) : (On) { });

	MenuItem[] file = {
		{ .label = "Open…", .keys = "primary+o", .on = cx.on_click(&Main.open) },
		{ .label = "Save", .keys = "primary+s", .on = cx.on_click(&Main.save) },
		{ .label = "Save As…", .keys = "primary+shift+s", .on = cx.on_click(&Main.save_as) },
	};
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
	cx.set_menu_bar(
		{ { .label = "File", .items = file }, { .label = "Edit", .items = edit }, { .label = "View", .items = view } }
	);
	Theme* t = cx.theme();
	cx.@div({ .flex = COLUMN, .grow = 1 }) {
		cx.view(self.bar);
		if (self.asking && modified) {
			cx.@div(
				{
					.flex = ROW,
					.align = CENTER,
					.gap = t.space * 2,
					.p = t.space * 2,
					.bg = t.surface,
					.border_color = t.border
				}
			) {
				cx.textf("Save the changes to %s before closing?", name_of(self.path), style: { .grow = 1 });
				button(cx, "Save", true, cx.on_click(&Main.save_and_close));
				button(cx, "Don't Save", false, cx.on_click(&Main.close_anyway));
				button(cx, "Cancel", false, cx.on_click(&Main.keep_open));
			};
		}
		cx.@div({ .flex = COLUMN, .grow = 1 }, cx.on_right_click(&Main.context_menu)) {
			cx.view(self.editor);
		};
	};
}

macro void button(Cx* cx, String label, bool primary, On on) {
	Theme* t = cx.theme();
	Style style = {
		.px = t.space * 3,
		.py = t.space,
		.rounded = t.radius.md,
		.bg = primary ? t.primary : t.background,
		.border = 1,
		.border_color = primary ? t.primary : t.border,
		.cursor = POINTER,
	};
	cx.@div(style, on) {
		cx.text(label, { .color = primary ? t.on_primary : t.text });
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
	if (args.len > 1) main.set_path(args[1]);
	if (catch app.open_window({ .title = "editor", .width = 720, .height = 480 }, main)) return 1;
	app.run();
	return 0;
}
