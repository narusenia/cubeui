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
 The kit's look of a file tree: rows with a chevron and a folder icon for folders and `icon_of` or `file_icon` for
 files, indented by FILE_TREE_INDENT a level, the active file on the selection color with its icon in the primary
 color, and a muted line when no folder is open or the folder is empty.
*>
fn void file_tree_skin(FileTree* self, Cx* cx) {
	Theme* t = cx.theme();
	if (!self.root.len) {
		cx.@div({ .flex = COLUMN, .grow = 1, .p = t.space * 3, .gap = t.space }) {
			cx.text("No folder open", { .color = t.muted, .font_size = t.font_size.sm });
		};
		return;
	}
	if (!self.rows.len()) {
		cx.@div({ .flex = COLUMN, .grow = 1, .p = t.space * 3 }) {
			cx.text("Empty folder", { .color = t.muted, .font_size = t.font_size.sm });
		};
		return;
	}
	float font_size = t.font_size.sm + 1;
	Style list_style = {
		.grow = 1,
		.py = t.space,
		.scroll_bar = { .width = 6, .color = t.muted.alpha(72) },
	};
	headless::@file_tree_list(cx, self, list_style, FILE_TREE_ROW_HEIGHT ; sz index) {
		bool active = self.is_active(index);
		Style row_style = {
			.flex = ROW,
			.align = CENTER,
			.pl = t.space * 2 + (float)self.rows[index].depth * FILE_TREE_INDENT,
			.pr = t.space * 2,
			.gap = t.space * 1.5f,
			.bg = active ? t.selection : { },
			.hover = { .bg = active ? t.selection : t.hover },
			.cursor = POINTER,
		};
		headless::@file_tree_row(cx, self, row_style, index ; FileTreeRow* entry, bool unused) {
			if (entry.is_dir) {
				cx.icon(entry.expanded ? Lucide.CHEVRON_DOWN : Lucide.CHEVRON_RIGHT, { .w = 12, .color = t.muted });
				cx.icon(entry.expanded ? Lucide.FOLDER_OPEN : Lucide.FOLDER, { .w = 14, .color = t.muted });
			} else {
				cx.box({ .w = 12 });
				Icon icon = self.icon_of ? self.icon_of(entry) : { };
				if (icon.is_empty()) icon = file_icon(entry.name);
				cx.icon(icon, { .w = 13, .color = active ? t.primary : t.muted });
			}
			cx.text(entry.name, { .color = t.text, .font_size = font_size, .ellipsis = true, .grow = 1 });
		};
	};
}
