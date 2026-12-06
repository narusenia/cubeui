module editor;
import qbui, qbui::kit, qbui::entity, std::io, std::io::file, std::math, std::collections::list;

const String SAMPLE = `// Click to place the caret; Alt-click adds one.
// Cmd+Alt+Up and Down add carets above and below (Ctrl+Alt elsewhere); Escape keeps one.
fn int main() {
	io::printn("hello");
	return 0;
}
`;

// Monospace fonts tried in order: macOS, Linux, Windows.
const String[*] MONOSPACE = { "Menlo", "DejaVu Sans Mono", "Consolas" };

const String[*] PANEL_TABS = { "Output", "Problems" };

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

// Colors a line of C3: line comments, strings and characters, numbers and keywords.
fn void highlight(String line, List{TextRun}* runs) {
	sz i = 0;
	while (i < line.len) {
		char c = line[i];
		sz start = i;
		switch {
			case c == '/' && i + 1 < line.len && line[i + 1] == '/':
				runs.push({ .start = i, .end = line.len, .color = COMMENT });
				return;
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

// The window: the menus, drawn by the kit where the OS has no menu bar, over a sidebar, the editor and a bottom panel.
struct Main {
	entity::Handle{kit::Editor} editor;
	entity::Handle{kit::MenuBar} bar;
	entity::Handle{kit::Split} sidebar;
	entity::Handle{kit::Split} panel;
	usz panel_tab;
	DString output; // what the app did, shown in the Output tab
	String path; // the file being edited, in mem; empty = not saved yet
	bool asking; // the window was asked to close with unsaved changes
}

fn void Main.free(&self) {
	self.path.free(mem);
	self.output.free();
}

// Add a line to the Output tab, and to stderr.
macro void Main.log(&self, String format, ...) {
	@pool() {
		String line = string::tformat(format, ...$vaarg);
		io::eprintn(line);
		self.output.appendf("%s\n", line);
	};
}

fn void Main.show_panel_tab(&self, Cx* cx, usz index) => self.panel_tab = index;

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
	bool wraps = self.editor.get(cx)!!.wrap;
	bool sidebar = !self.sidebar.get(cx)!!.collapsed;
	bool panel = !self.panel.get(cx)!!.collapsed;
	MenuItem[] view = {
		{ .label = "Wrap Lines", .on = cx.on_click(&Main.toggle_wrap), .checked = wraps },
		{
			.label = "Sidebar",
			.keys = "primary+b",
			.on = cx.on_click(self.sidebar, kit::SplitToggle.TOGGLE),
			.checked = sidebar
		},
		{
			.label = "Panel",
			.keys = "primary+j",
			.on = cx.on_click(self.panel, kit::SplitToggle.TOGGLE),
			.checked = panel
		},
	};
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
				kit::button(cx, "Save", cx.on_click(&Main.save_and_close), PRIMARY);
				kit::button(cx, "Don't Save", cx.on_click(&Main.close_anyway));
				kit::button(cx, "Cancel", cx.on_click(&Main.keep_open));
			};
		}
		kit::@split(cx, self.sidebar ; int side) {
			if (side == 0) {
				kit::@panel(cx, self.sidebar, { "Explorer" }, 0, &Main.show_panel_tab) {
					cx.@div({ .flex = COLUMN, .gap = t.space, .p = t.space * 2 }) {
						cx.text(name_of(self.path), { .color = t.text, .ellipsis = true });
						cx.text(
							self.path.len ? self.path : "not saved yet",
							{ .color = t.muted, .font_size = t.font_size.sm, .ellipsis = true }
						);
					};
				};
			} else {
				kit::@split(cx, self.panel ; int part) {
					if (part == 0) {
						cx.@div({ .flex = COLUMN, .grow = 1 }, cx.on_right_click(&Main.context_menu)) {
							cx.view(self.editor);
						};
					} else {
						kit::@panel(cx, self.panel, PANEL_TABS[..], self.panel_tab, &Main.show_panel_tab) {
							cx.text(
								self.panel_tab == 0 ? (self.output.len() ? self.output.str_view() : "Nothing yet.")
									: "No problems.",
								{ .p = t.space * 2, .color = t.muted, .font_size = t.font_size.sm }
							);
						};
					}
				};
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

	kit::Editor code = kit::editor(mem, text, mono, 13);
	code.highlight = &highlight;
	code.complete_words = true;
	entity::Handle{kit::Editor} editor = entity::create(&app, code);
	if (args.len > 1) free(text);
	Main main = {
		.editor = editor,
		.bar = entity::create(&app, kit::menu_bar()),
		.sidebar = entity::create(&app, kit::split(200, min: 120, min_other: 240)),
		.panel = entity::create(&app, kit::split(140, min: 60, min_other: 120, sized: SECOND, vertical: true)),
	};
	main.output.init(mem);
	if (args.len > 1) main.set_path(args[1]);
	if (catch app.open_window({ .title = "editor", .width = 720, .height = 480 }, main)) return 1;
	app.run();
	return 0;
}
