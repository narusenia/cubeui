module editor;
import qbui, qbui::kit, qbui::entity, rope, std::io, std::io::file, std::io::path, std::math, std::collections::list;
import std::os::env;

const String SAMPLE = `// Click to place the caret; Alt-click adds one.
// Cmd+Alt+Up and Down add carets above and below (Ctrl+Alt elsewhere); Escape keeps one.
fn int main() {
	io::printn("hello");
	return 0;
}
`;

// Monospace fonts tried in order: macOS, Linux, Windows.
const String[*] MONOSPACE = { "Menlo", "DejaVu Sans Mono", "Consolas" };


// The id of the file's tab in the dock, a document the app opens and closes.
const String DOCUMENT = "file";

// The layout before one is saved: the explorer on the left, the editor over the output and problems.
const String LAYOUT = `{"split": "row", "share": 0.28,
	"first": {"tabs": ["explorer"], "shown": "explorer"},
	"second": {"split": "column", "share": 0.7,
		"first": {"tabs": ["editor"], "shown": "editor"},
		"second": {"tabs": ["output", "problems"], "shown": "output"}}}`;

const String[*] KEYWORDS = {
	"fn",
	"macro",
	"struct",
	"enum",
	"union",
	"module",
	"import",
	"const",
	"return",
	"if",
	"else",
	"for",
	"foreach",
	"while",
	"do",
	"switch",
	"case",
	"default",
	"break",
	"continue",
	"defer",
	"alias",
	"true",
	"false",
	"null",
	"void",
	"bool",
	"int",
	"uint",
	"long",
	"ulong",
	"float",
	"double",
	"char",
	"String",
	"sz",
	"usz",
};

// Syntax colors, the same in light and dark themes.
const Color KEYWORD = { 0xc6, 0x78, 0xdd, 255 };
const Color STRING = { 0x50, 0xa1, 0x4f, 255 };
const Color NUMBER = { 0xd1, 0x9a, 0x66, 255 };
const Color COMMENT = { 0x8a, 0x8f, 0x98, 255 };

// Which lines start inside a block comment, kept up to date from the line an edit starts at.
List{bool} inside;

// Where the block comment that is open at `from` in `line` ends, after its `*/`; -1 when it goes on past the line.
fn sz comment_end(String line, sz from) {
	for (sz i = from; i + 1 < line.len; i++) if (line[i] == '*' && line[i + 1] == '/') return i + 2;
	return -1;
}

// Whether a block comment is still open at the end of `line`, which starts inside one or not.
fn bool ends_inside(String line, bool open) {
	sz i = open ? comment_end(line, 0) : 0;
	if (i < 0) return true;
	while (i + 1 < line.len) {
		if (line[i] == '/' && line[i + 1] == '/') return false;
		if (line[i] == '"' || line[i] == '\'') {
			char quote = line[i++];
			while (i < line.len && line[i] != quote) i += line[i] == '\\' ? 2 : 1;
			i++;
		} else if (line[i] == '/' && line[i + 1] == '*') {
			i = comment_end(line, i + 2);
			if (i < 0) return true;
		} else {
			i++;
		}
	}
	return false;
}

// The buffer's change hook: the lines between the change's start and end take its new line count, and the lines from
// its start get their state again, up to the first one past it whose state stays the same.
fn void track_comments(void* data, rope::Buffer* buffer, rope::Change c) {
	for (sz i = c.start_line; i < c.old_end_line; i++) inside.remove_at(c.start_line + 1);
	for (sz i = c.start_line; i < c.new_end_line; i++) inside.insert_at(c.start_line + 1, false);
	sz count = inside.len();
	for (sz i = c.start_line; i + 1 < count; i++) {
		@pool() {
			bool next = ends_inside(buffer.text.line(tmem, i), inside[i]);
			if (i >= c.new_end_line && inside[i + 1] == next) return;
			inside[i + 1] = next;
		};
	}
}

// Colors a line of C3: comments, also those over several lines, strings and characters, numbers and keywords.
fn void highlight(void* data, Theme* theme, sz row, String line, List{TextRun}* runs) {
	sz i = 0;
	if (row < inside.len() && inside[row]) {
		sz end = comment_end(line, 0);
		i = end < 0 ? line.len : end;
		runs.push({ .start = 0, .end = i, .color = COMMENT });
	}
	while (i < line.len) {
		char c = line[i];
		sz start = i;
		switch {
			case c == '/' && i + 1 < line.len && line[i + 1] == '/':
				runs.push({ .start = i, .end = line.len, .color = COMMENT });
				return;
			case c == '/' && i + 1 < line.len && line[i + 1] == '*':
				sz end = comment_end(line, i + 2);
				i = end < 0 ? line.len : end;
				runs.push({ .start = start, .end = i, .color = COMMENT });
			case c == '"' || c == '\'' || c == '`':
				i++;
				while (i < line.len && line[i] != c) i += line[i] == '\\' ? 2 : 1;
				i = math::min(i + 1, line.len);
				runs.push({ .start = start, .end = i, .color = STRING });
			case c.is_digit():
				while (i < line.len && (line[i].is_alnum() || line[i] == '.' || line[i] == '_')) i++;
				runs.push({ .start = start, .end = i, .color = NUMBER });
			case c.is_alpha() || c == '_':
				while (i < line.len && (line[i].is_alnum() || line[i] == '_')) i++;
				foreach (word : KEYWORDS) {
					if ((String)line[start:i - start] != word) continue;
					runs.push({ .start = start, .end = i, .color = KEYWORD });
					break;
				}
			default: i++;
		}
	}
}

// The window: the menus, drawn by the kit where the OS has no menu bar, over a dock of the explorer, the file's tab,
// the output and the problems, whose tabs can be dragged; closing the file's tab leaves the editor area empty.
struct Main {
	entity::Handle{kit::Editor} editor;
	entity::Handle{kit::MenuBar} bar;
	entity::Handle{kit::Dock} dock;
	DString output; // what the app did, shown in the Output tab
	String path; // the file being edited, in mem; empty = not saved yet
	bool asking; // the window or the file's tab was asked to close with unsaved changes
	bool closing_document; // it was the file's tab
}

fn void Main.free(&self) {
	self.path.free(mem);
	self.output.free();
}

// Add a line to the Output tab, and to stderr.
macro void Main.log(&self, String format, ...) @format(1) {
	@pool() {
		String line = string::tformat(format, ...$vaarg);
		io::eprintn(line);
		self.output.appendf("%s\n", line);
	};
}

fn void Main.open(&self, Cx* cx) {
	@pool() {
		String[] paths = cx.choose_files({ .title = "Open" }, tmem);
		if (!paths.len) return;
		char[]? data = file::load_temp(paths[0]);
		if (catch err = data) {
			self.log("cannot read %s: %s", paths[0], err);
			return;
		}
		self.editor.get(cx)!!.set_text((String)data);
		self.set_path(paths[0]);
		self.log("opened %s", paths[0]);
	};
	(void)self.editor.notify(cx);
	self.dock.@change(cx ; kit::Dock* d) {
		d.open(DOCUMENT, name_of(self.path));
	};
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
			self.log("cannot write %s: %s", self.path, err);
			return false;
		}
	};
	self.log("saved %s", self.path);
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
	if (self.write(cx, false)) self.close_anyway(cx);
}

fn void Main.close_anyway(&self, Cx* cx) {
	if (!self.closing_document) return cx.close_window();
	self.asking = false;
	self.closing_document = false;
	self.editor.get(cx)!!.set_text("");
	(void)self.editor.notify(cx);
	self.set_path("");
	self.dock.@change(cx ; kit::Dock* d) {
		d.remove(d.find(DOCUMENT));
	};
}

fn void Main.keep_open(&self, Cx* cx) {
	self.asking = false;
	self.closing_document = false;
}

// The file's close button or a middle click on its tab: ask first when it has unsaved changes.
fn void Main.close_document(&self, Cx* cx) {
	self.closing_document = true;
	if (self.editor.get(cx)!!.modified()) {
		self.asking = true;
	} else {
		self.close_anyway(cx);
	}
}

// The file name of `path`, for the title; "untitled" when there is none.
fn String name_of(String path) {
	if (!path.len) return "untitled";
	foreach_r (i, c : path) {
		if (c == '/' || c == '\\') return path[i + 1..];
	}
	return path;
}

fn void Main.edit(&self, Cx* cx, kit::EditorAction action) {
	self.editor.@change(cx ; kit::Editor* e) {
		e.act(cx, action);
	};
}

fn void Main.toggle_wrap(&self, Cx* cx) {
	self.editor.@change(cx ; kit::Editor* e) {
		e.wrap = !e.wrap;
	};
}

fn void Main.context_menu(&self, Cx* cx) {
	cx.show_menu(
		{
			{ .label = "Cut", .on = cx.on_click(&Main.edit, kit::EditorAction.CUT) },
			{ .label = "Copy", .on = cx.on_click(&Main.edit, kit::EditorAction.COPY) },
			{ .label = "Paste", .on = cx.on_click(&Main.edit, kit::EditorAction.PASTE) },
		}
	);
}

fn void Main.render(&self, Cx* cx) {
	kit::Editor* e = self.editor.get(cx)!!; // read, so that edits render the title and the guard again
	bool modified = e.modified();
	cx.set_title(name_of(self.path));
	cx.set_edited(modified);
	cx.guard_close(modified ? cx.on_click(&Main.ask_close) : (On) { });
	kit::Dock* dock = self.dock.get(cx)!!;
	int document = dock.find(DOCUMENT);
	if (document >= 0) {
		String name = name_of(self.path);
		dock.panels[document].modified = modified;
		dock.panels[document].icon = kit::file_icon(name);
		if (dock.panels[document].title != name) dock.rename(document, name);
	}

	MenuItem[] file = {
		{ .label = "Open…", .keys = "primary+o", .on = cx.on_click(&Main.open) },
		{ .label = "Save", .keys = "primary+s", .on = cx.on_click(&Main.save), .disabled = document < 0 },
		{
			.label = "Save As…",
			.keys = "primary+shift+s",
			.on = cx.on_click(&Main.save_as),
			.disabled = document < 0
		},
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
	bool wraps = self.editor.get(cx)!!.wrap;
	MenuItem[] view = { { .label = "Wrap Lines", .on = cx.on_click(&Main.toggle_wrap), .checked = wraps } };
	cx.set_menu_bar(
		{ { .label = "File", .items = file }, { .label = "Edit", .items = edit }, { .label = "View", .items = view } }
	);
	Theme* t = cx.theme();
	kit::on_dock_close(cx, self.dock, cx.on_click(&Main.close_document));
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
				kit::button(cx, "Save", cx.on_click(&Main.save_and_close), PRIMARY);
				kit::button(cx, "Don't Save", cx.on_click(&Main.close_anyway));
				kit::button(cx, "Cancel", cx.on_click(&Main.keep_open));
			};
		}
		kit::@dock(cx, self.dock ; String id) {
			switch (id) {
				case "explorer":
					cx.@div({ .flex = COLUMN, .gap = t.space, .p = t.space * 2 }) {
						cx.text(name_of(self.path), { .color = t.text, .ellipsis = true });
						cx.text(
							self.path.len ? self.path : "not saved yet",
							{ .color = t.muted, .font_size = t.font_size.sm, .ellipsis = true }
						);
					};
				case DOCUMENT:
					cx.@div({ .flex = COLUMN, .grow = 1 }, cx.on_right_click(&Main.context_menu)) {
						cx.view(self.editor);
					};
				case "editor": // the editor area with no file open
					cx.@div({ .flex = COLUMN, .grow = 1, .align = CENTER, .justify = CENTER, .gap = t.space * 2 }) {
						cx.text("No file open", { .color = t.muted });
						kit::button(cx, "Open…", cx.on_click(&Main.open));
					};
				case "output":
					cx.text(
						self.output.len() ? self.output.str_view() : "Nothing yet.",
						{ .p = t.space * 2, .color = t.muted, .font_size = t.font_size.sm }
					);
				default:
					cx.text("No problems.", { .p = t.space * 2, .color = t.muted, .font_size = t.font_size.sm });
			}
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

	kit::Editor code = kit::editor(text, mono, 13);
	code.highlight = &highlight;
	inside.init(mem);
	defer inside.free();
	inside.push(false);
	code.buffer.on_change = &track_comments;
	sz last = code.buffer.text.line_count() - 1;
	track_comments(null, &code.buffer, { .new_end = code.buffer.text.len(), .new_end_line = last }); // every line
	code.complete_words = true;
	entity::Handle{kit::Editor} editor = entity::create(&app, code);
	if (args.len > 1) free(text);
	Main main = {
		.editor = editor,
		.bar = entity::create(&app, kit::menu_bar()),
		.dock = entity::create(&app, read_layout()),
	};
	main.output.init(mem);
	if (args.len > 1) main.set_path(args[1]);
	if (catch app.open_window({ .title = "editor", .width = 720, .height = 480 }, main)) return 1;
	app.run();
	save_layout(main.dock.get(&app)!!);
	return 0;
}

// The file the dock's layout is kept in between launches, in the temporary allocator.
fn String? layout_file() => (String)env::get_config_dir(tmem)!.tappend("qbui-editor-layout.json")!;

// The dock with the layout saved at the last launch, or the first one.
fn kit::Dock read_layout() {
	kit::Dock dock = kit::dock();
	dock.add_center("editor");
	dock.add("explorer", "Explorer", qbui::icon(Lucide.FOLDER), LEFT);
	dock.add("output", "Output", qbui::icon(Lucide.TERMINAL), BOTTOM, sheet: true);
	dock.add("problems", "Problems", qbui::icon(Lucide.TRIANGLE_ALERT), RIGHT, sheet: true);
	dock.open(DOCUMENT, "untitled"); // before the layout, which puts it back where it was; titled once rendered
	@pool() {
		String saved;
		if (try path = layout_file()) saved = (String)file::load_temp(path) ?? "";
		if (catch dock.load(saved)) dock.load(LAYOUT)!!;
	};
	return dock;
}

fn void save_layout(kit::Dock* dock) {
	@pool() {
		String? to = layout_file();
		if (catch to) return;
		if (catch err = file::save(to, dock.save(tmem))) io::eprintfn("cannot save the layout to %s: %s", to, err);
	};
}
