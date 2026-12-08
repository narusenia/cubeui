// A tree of the files under a folder in the kit's look, as an editor's sidebar shows.
module qbui::kit;
import qbui, qbui::kit::headless;

<* Height of a row of a file tree, in logical pixels. *>
const float FILE_TREE_ROW_HEIGHT = headless::FILE_TREE_ROW_HEIGHT;

<* How far a file tree indents each level, in logical pixels. *>
const float FILE_TREE_INDENT = 14;

<* A row a file tree shows; see `kit::headless::FileTreeRow`. *>
alias FileTreeRow = headless::FileTreeRow;

<* The files and folders under a folder; see `kit::headless::FileTree`. *>
alias FileTree = headless::FileTree;

<* The icon a file tree shows for the file of `row`, such as one by its language. *>
alias FileIconFn = headless::FileIconFn;

<* Whether a file tree skips an entry when it reads a folder; see `kit::headless::FileIgnoreFn`. *>
alias FileIgnoreFn = headless::FileIgnoreFn;

<* How an app marks a row of a file tree; see `kit::headless::FileDecor`. *>
alias FileDecor = headless::FileDecor;

<* How the app marks a row of a file tree; see `kit::headless::FileDecorFn`. *>
alias FileDecorFn = headless::FileDecorFn;

<* The entries a file tree skips when its `ignore_of` is null: `.git` and `.DS_Store`. *>
alias ignored_by_default = headless::ignored_by_default;

<* How a file tree renders in the app's own look; see `kit::headless::FileTreeSkin`. *>
alias FileTreeSkin = headless::FileTreeSkin;

<* How the kit's skin draws a file tree; see `kit::headless::FileTreeLook`. *>
alias FileTreeLook = headless::FileTreeLook;

<* Makes a file tree's look from the theme, on each render. *>
alias FileTreeLookOf = headless::FileTreeLookOf;

<*
 An icon for a file named `name`, by its extension: source code, data, configuration, text, images, archives and
 shell scripts each have one; other files get a plain file icon. Extensions are compared as written, in lower case.
*>
fn Icon file_icon(String name) {
	sz? dot = name.rindex_of_char('.');
	if (catch dot) return qbui::icon(Lucide.FILE);
	switch (name[dot + 1..]) {
		case "c3":
		case "c3i":
		case "c":
		case "h":
		case "cc":
		case "cpp":
		case "hpp":
		case "m":
		case "mm":
		case "rs":
		case "go":
		case "zig":
		case "py":
		case "rb":
		case "lua":
		case "js":
		case "jsx":
		case "ts":
		case "tsx":
		case "java":
		case "kt":
		case "swift":
		case "cs":
		case "html":
		case "css":
		case "glsl":
		case "wgsl":
		case "metal":
			return qbui::icon(Lucide.FILE_CODE);
		case "json":
		case "jsonc":
			return qbui::icon(Lucide.FILE_BRACES);
		case "toml":
		case "yaml":
		case "yml":
		case "ini":
		case "xml":
			return qbui::icon(Lucide.FILE_COG);
		case "md":
		case "txt":
		case "rst":
			return qbui::icon(Lucide.FILE_TEXT);
		case "png":
		case "jpg":
		case "jpeg":
		case "gif":
		case "svg":
		case "webp":
		case "ico":
		case "ppm":
			return qbui::icon(Lucide.FILE_IMAGE);
		case "zip":
		case "tar":
		case "gz":
		case "tgz":
		case "xz":
		case "zst":
		case "7z":
			return qbui::icon(Lucide.FILE_ARCHIVE);
		case "sh":
		case "bash":
		case "zsh":
		case "fish":
		case "ps1":
		case "bat":
			return qbui::icon(Lucide.FILE_TERMINAL);
		default:
			return qbui::icon(Lucide.FILE);
	}
}

<* A file tree of the folder at `root`, or of no folder when empty, in the kit's look. Released with its entity. *>
fn FileTree file_tree(String root = "") {
	FileTree ft = headless::file_tree(root);
	ft.skin = &file_tree_skin;
	return ft;
}

<*
 The kit's look of a file tree: rows FILE_TREE_ROW_HEIGHT tall with a chevron and a folder icon for folders and
 `icon_of` or `file_icon` for files, indented by FILE_TREE_INDENT a level, the active file on the selection color with
 its icon in the primary color, a row's badge from `decor_of` small at its end, and a muted line when no folder is open
 or the folder is empty.
*>
fn FileTreeLook file_tree_look(Theme* t) {
	Style row = {
		.flex = ROW,
		.align = CENTER,
		.pl = t.space * 2,
		.pr = t.space * 2,
		.gap = t.space * 1.5f,
		.hover = { .bg = t.hover },
		.cursor = POINTER,
	};
	Style active_row = row;
	active_row.bg = t.selection;
	active_row.hover = { .bg = t.selection };
	Style name = { .color = t.text, .font_size = t.font_size.sm + 1, .ellipsis = true, .grow = 1 };
	return {
		.empty = { .flex = COLUMN, .grow = 1, .p = t.space * 3, .gap = t.space },
		.empty_text = { .color = t.muted, .font_size = t.font_size.sm },
		.list = { .grow = 1, .py = t.space, .scroll_bar = { .width = 6, .color = t.muted.alpha(72) } },
		.row_height = FILE_TREE_ROW_HEIGHT,
		.indent = FILE_TREE_INDENT,
		.row = row,
		.active_row = active_row,
		.chevron = { .w = 12, .color = t.muted },
		.chevron_open = qbui::icon(Lucide.CHEVRON_DOWN),
		.chevron_closed = qbui::icon(Lucide.CHEVRON_RIGHT),
		.folder = { .w = 14, .color = t.muted },
		.folder_open = qbui::icon(Lucide.FOLDER_OPEN),
		.folder_closed = qbui::icon(Lucide.FOLDER),
		.file = { .w = 13, .color = t.muted },
		.active_file = { .w = 13, .color = t.primary },
		.name = name,
		.active_name = name,
		.badge = { .color = t.muted, .font_size = t.font_size.sm },
	};
}

<* Draws a file tree in its `look_of`, or in `file_tree_look` of the theme. *>
fn void file_tree_skin(FileTree* self, Cx* cx) {
	Theme* t = cx.theme();
	FileTreeLook look = self.look_of ? self.look_of(t) : file_tree_look(t);
	if (!self.root.len || !self.rows.len()) {
		cx.@div(look.empty) {
			cx.text(self.root.len ? "Empty folder" : "No folder open", look.empty_text);
		};
		return;
	}
	headless::@file_tree_list(cx, self, look.list, look.row_height ?: FILE_TREE_ROW_HEIGHT ; sz index) {
		bool active = self.is_active(index);
		Style row = active ? look.active_row : look.row;
		row.pl += (float)self.rows[index].depth * look.indent;
		headless::@file_tree_row(cx, self, row, index ; FileTreeRow* entry, bool unused) {
			if (entry.is_dir) {
				cx.icon(entry.expanded ? look.chevron_open : look.chevron_closed, look.chevron);
				cx.icon(entry.expanded ? look.folder_open : look.folder_closed, look.folder);
			} else {
				cx.box({ .w = look.chevron.w });
				Icon icon = self.icon_of ? self.icon_of(entry) : { };
				if (icon.is_empty()) icon = file_icon(entry.name);
				cx.icon(icon, active ? look.active_file : look.file);
			}
			FileDecor decor = self.decor(index);
			Style name = active ? look.active_name : look.name;
			Style badge = look.badge;
			if (decor.color.a) {
				name.color = decor.color;
				badge.color = decor.color;
			}
			cx.text(entry.name, name);
			if (decor.badge.len) cx.text(decor.badge, badge);
		};
	};
}
