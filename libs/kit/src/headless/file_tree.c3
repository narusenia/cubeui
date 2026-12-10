// A tree of the files under a folder, read a folder at a time as the user opens it, as an editor's sidebar shows; its
// look is its skin's.
module qbui::kit::headless;
import qbui, qbui::logging, std::collections::list, std::io::path, std::math, std::sort;

<* Height of a row of a file tree unless its skin sets another, in logical pixels. *>
const float FILE_TREE_ROW_HEIGHT = 24;

<* A row a file tree shows: a file, or a folder that may be open. *>
struct FileTreeRow {
	String path; // heap path on disk
	String name; // heap display name (basename)
	int depth; // nesting level under the root (0 for direct children)
	bool is_dir;
	bool expanded; // true when a directory's immediate children are spliced in below it
}

<*
 The files and folders under `root`, folders first, skipping what `ignore_of` says (`.git` and `.DS_Store` unless
 set). A click opens or closes a folder, read when it opens; a click on a file makes it `selected_path` and the active
 file, and sends `changed` (listen with `on_change`); a right click on a row sends `menu_asked` (listen with `on_menu`).
 Make one with `file_tree` and create it as an entity; it draws what its `skin` draws.
*>
struct FileTree {
	String root; // heap path of the open folder; empty when no folder is open
	List{FileTreeRow} rows; // visible rows in depth-first order
	String active_path; // heap path of the active file, highlighted in the tree
	String selected_path; // heap path of the file last clicked by the user
	Scroll scroll;
	Kept changed; // sent when a file row is clicked; read `selected_path` in the handler
	String menu_path; // heap path of the row last right-clicked, which sent `menu_asked`
	Kept menu_asked; // sent when a row is right-clicked; read `menu_path` in the handler
	FileIgnoreFn ignore_of; // whether a folder's entry is skipped when read; null = `ignored_by_default`
	FileDecorFn decor_of; // how a row is marked, such as by its Git status; null = none
	void* hook_data; // what `ignore_of` and `decor_of` get as `data`, such as the app's state; must outlive the tree
	FileIconFn icon_of; // the icon of a file's row; null, or a zero Icon from it, = `kit::file_icon` of its name
	float row_height; // of every row, as the last render laid them out; 0 = FILE_TREE_ROW_HEIGHT
	FileTreeSkin skin; // renders it; null = nothing
	FileTreeLookOf look_of; // the look the styled kit's skin draws in, made on each render; null = `kit::file_tree_look`
}

<*
 Send the message, or run the method, given as `cx.on_click` takes them, when a file row is clicked; read
 `selected_path` in the
 handler. Call it in the render that places the
 component: `self.file_tree.on_change(cx, &Main.file_tree_changed);`. Values set from code send nothing.
*>
macro void Handle{FileTree}.on_change(self, Cx* cx, ...) => cx.keep(&self.peek(cx).changed, cx.handler(...$vaarg));

<*
 Send the message, or run the method, given as `cx.on_click` takes them, when a row is right-clicked, to open a context
 menu for
 it with `cx.show_menu`; read `menu_path` in the handler. Call it in the render that places the component:
 `self.file_tree.on_menu(cx, &Main.file_menu);`. Without it, a right click on a row does nothing.
*>
macro void Handle{FileTree}.on_menu(self, Cx* cx, ...) => cx.keep(&self.peek(cx).menu_asked, cx.handler(...$vaarg));

<*
 How the styled kit's skin draws a file tree: styles of its parts, the size of its rows and its icons. Make one with
 the styled kit's `file_tree_look` and change the fields that differ.
*>
struct FileTreeLook {
	Style empty; // the column of the line shown when no folder is open or the folder is empty
	Style empty_text; // that line
	Style list; // the rows, which scroll under its `scroll_bar`
	float row_height; // of every row; 0 = FILE_TREE_ROW_HEIGHT
	float indent; // added to a row's left padding for each level it is nested
	Style row; // a row, a row of its icons and name
	Style active_row; // the row of the active file
	Style chevron; // before a folder; files get the room empty
	Icon chevron_open; // the chevron of an open folder
	Icon chevron_closed; // the chevron of a closed folder
	Style folder; // a folder's icon
	Icon folder_open; // the icon of an open folder
	Icon folder_closed; // the icon of a closed folder
	Style file; // a file's icon, from `icon_of` or `kit::file_icon`
	Style active_file; // the active file's icon
	Style name; // the name of a file or folder
	Style active_name; // the name of the active file
	Style badge; // the short text at the end of a row from `decor_of`
}

<* Makes a file tree's look from the theme, on each render. *>
alias FileTreeLookOf = fn FileTreeLook(Theme* theme);

<*
 How a file tree renders in the app's own look: `kit::headless::@file_tree_list` holding an `@file_tree_row` for each
 row in view, or what it shows when `root` is empty or has no rows.
*>
alias FileTreeSkin = fn void(FileTree* self, Cx* cx);

<* The icon a file tree shows for the file of `row`, such as one by its language. *>
alias FileIconFn = fn Icon(FileTreeRow* row);

<*
 Whether a file tree skips the entry of `row` when it reads a folder, such as build output; `data` is the tree's
 `hook_data`. The row's strings live only for the call.
*>
alias FileIgnoreFn = fn bool(void* data, FileTreeRow* row);

<* How an app marks a row of a file tree, such as by its Git status; a zero one marks nothing. *>
struct FileDecor {
	Color color; // of the row's name and badge; zero alpha = the look's
	String badge; // short text at the end of the row, such as "M"; copied when drawn, so it may be temporary
}

<* How the app marks the row `row` of a file tree; `data` is the tree's `hook_data`. Called for each row drawn. *>
alias FileDecorFn = fn FileDecor(void* data, FileTreeRow* row);

<* The entries a file tree skips when its `ignore_of` is null: `.git` and `.DS_Store`. *>
fn bool ignored_by_default(void* data, FileTreeRow* row) => row.name == ".git" || row.name == ".DS_Store";

<* A file tree of the folder at `root`, or of no folder when empty, without a skin. Released with its entity. *>
fn FileTree file_tree(String root = "") {
	FileTree ft;
	ft.rows.init(mem);
	if (root.len) (void)ft.load(root);
	return ft;
}

<* Free all owned strings, rows and listeners of the file tree. *>
fn void FileTree.free(&self) {
	free_rows(&self.rows);
	self.rows.free();
	if (self.root.ptr) self.root.free(mem);
	if (self.active_path.ptr) self.active_path.free(mem);
	if (self.selected_path.ptr) self.selected_path.free(mem);
	if (self.menu_path.ptr) self.menu_path.free(mem);
	self.changed.free();
	self.menu_asked.free();
}

<* Load the top-level entries of `root`, replacing any previous tree; false when `root` cannot be read. *>
fn bool FileTree.load(&self, String root) {
	free_rows(&self.rows);
	replace_string(&self.root, root);
	self.scroll = { };
	if (!root.len) return true;
	return read_dir_rows(self, root, 0, &self.rows);
}

<*
 Read the folders in view again, as after files changed on disk, keeping open the folders that were and still exist,
 the scroll, and the active and selected file; false when `root` cannot be read.
*>
fn bool FileTree.refresh(&self) {
	if (!self.root.len) return true;
	@pool() {
		List{String} open;
		open.init(tmem);
		foreach (row : self.rows) {
			if (row.expanded) open.push(row.path.tcopy());
		}
		free_rows(&self.rows);
		if (!read_dir_rows(self, self.root, 0, &self.rows)) return false;
		// a folder opened here splices its children in after it, so the loop reaches them next
		for (sz i = 0; i < self.rows.len(); i++) {
			if (self.rows[i].is_dir && open.contains(self.rows[i].path)) (void)expand_row(self, i);
		}
	};
	clamp_scroll(self);
	return true;
}

<* Highlight `path` as the active file in the tree (empty clears the highlight). *>
fn void FileTree.set_active(&self, String path) => replace_string(&self.active_path, path);

<* Expand or collapse the directory at `index`; false when `index` is out of range or not a directory. *>
fn bool FileTree.toggle(&self, sz index) {
	if (index < 0 || index >= self.rows.len()) return false;
	FileTreeRow* row = &self.rows[index];
	if (!row.is_dir) return false;
	if (row.expanded) {
		collapse_row(self, index);
		return true;
	}
	return expand_row(self, index);
}

<* Handle a click on row `index`: toggle folders in place, or select files and notify listeners. *>
fn void FileTree.click_row(&self, Cx* cx, usz index) {
	if (index >= (usz)self.rows.len()) return cx.skip_render();
	FileTreeRow* row = &self.rows[(sz)index];
	if (row.is_dir) {
		(void)self.toggle((sz)index);
		return;
	}
	replace_string(&self.selected_path, row.path);
	replace_string(&self.active_path, row.path);
	cx.send(self.changed);
}

<* What a right click on row `index` does: make its path `menu_path` and send `menu_asked` (`on_menu`). *>
fn void FileTree.ask_menu(&self, Cx* cx, usz index) {
	cx.skip_render();
	if (index >= (usz)self.rows.len()) return;
	replace_string(&self.menu_path, self.rows[(sz)index].path);
	cx.send(self.menu_asked);
}

<* How the app marks the row at `index`, from `decor_of`; zero without one. *>
fn FileDecor FileTree.decor(&self, sz index) => self.decor_of ? self.decor_of(self.hook_data, &self.rows[index]) : { };

<* Whether the row at `index` is the active file, which a skin highlights. *>
fn bool FileTree.is_active(&self, sz index) {
	FileTreeRow* row = &self.rows[index];
	return !row.is_dir && self.active_path.len && row.path == self.active_path;
}

fn void FileTree.render(&self, Cx* cx) {
	if (self.skin) return self.skin(self, cx);
	cx.box();
}

<*
 The list of a file tree's skin, with `style`: rows `row_height` logical pixels tall, of which only those in view
 render; the body renders the row at its index, with `@file_tree_row`.
*>
macro void @file_tree_list(Cx* cx, FileTree* tree, Style style, float row_height; @body(sz index)) {
	tree.row_height = row_height;
	cx.@uniform_list(&tree.scroll, tree.rows.len(), row_height, style ; sz index) {
		@body(index);
	};
}

<*
 The row at `index` of a file tree, with `style`, as tall as its rows; the body gets the row and whether it is the
 active file. A click opens or closes a folder, or makes a file the active one and sends the change; a right click
 sends `menu_asked` (`on_menu`).
*>
macro void @file_tree_row(Cx* cx, FileTree* tree, Style style, sz index; @body(FileTreeRow* row, bool active)) {
	style.h = tree.row_height;
	cx.@div(style, cx.on_click(&FileTree.click_row, (usz)index), cx.on_right_click(&FileTree.ask_menu, (usz)index)) {
		@body(&tree.rows[index], tree.is_active(index));
	};
}

fn int compare_tree_rows(FileTreeRow a, FileTreeRow b) @private {
	if (a.is_dir != b.is_dir) return a.is_dir ? -1 : 1;
	int cmp = a.name.compare_to_ignore_case(b.name);
	return cmp != 0 ? cmp : a.name.compare_to(b.name);
}

fn bool read_dir_rows(FileTree* tree, String dir_path, int depth, List{FileTreeRow}* out) @private {
	@pool() {
		path::Path? dir = path::tnew(dir_path);
		if (catch err = dir) {
			logging::warn("cannot read folder %s: %s", dir_path, err);
			return false;
		}
		path::PathList? entries = path::ls(tmem, dir, relative: true);
		if (catch err = entries) {
			logging::warn("cannot list folder %s: %s", dir_path, err);
			return false;
		}
		sz start = out.len();
		foreach (entry : entries) {
			String name = entry;
			if (!name.len) continue;
			path::Path? full = dir.tappend(name);
			if (catch full) continue;
			FileTreeRow row = { .path = (String)full, .name = name, .depth = depth, .is_dir = path::is_dir(full) };
			if (tree.ignore_of ? tree.ignore_of(tree.hook_data, &row) : ignored_by_default(null, &row)) continue;
			row.path = row.path.copy(mem);
			row.name = row.name.copy(mem);
			out.push(row);
		}
		if (out.len() > start + 1) {
			quicksort(out.array_view()[start..], &compare_tree_rows);
		}
	};
	return true;
}

fn bool expand_row(FileTree* self, sz index) @private {
	List{FileTreeRow} children;
	children.init(mem);
	defer children.free();

	FileTreeRow* parent = &self.rows[index];
	if (!read_dir_rows(self, parent.path, parent.depth + 1, &children)) {
		free_rows(&children);
		return false;
	}
	parent.expanded = true;
	sz count = children.len();
	if (!count) return true;

	sz old_len = self.rows.len();
	for (sz i = 0; i < count; i++) self.rows.push({ });
	for (sz i = old_len - 1; i > index; i--) self.rows[i + count] = self.rows[i];
	for (sz i = 0; i < count; i++) self.rows[index + 1 + i] = children[i];
	return true;
}

fn void collapse_row(FileTree* self, sz index) @private {
	int parent_depth = self.rows[index].depth;
	self.rows[index].expanded = false;
	sz end = index + 1;
	while (end < self.rows.len() && self.rows[end].depth > parent_depth) {
		free_tree_row(&self.rows[end]);
		end++;
	}
	sz removed = end - (index + 1);
	if (!removed) return;

	sz remaining = self.rows.len() - end;
	for (sz i = 0; i < remaining; i++) self.rows[index + 1 + i] = self.rows[end + i];
	for (sz i = 0; i < removed; i++) (void)self.rows.pop();
	clamp_scroll(self);
}

// Keep the scroll within the rows, which may have become fewer.
fn void clamp_scroll(FileTree* self) @private {
	if (self.scroll.view_h > 0) {
		float row_h = self.row_height ?: FILE_TREE_ROW_HEIGHT;
		float max_y = math::max(0f, (float)self.rows.len() * row_h - self.scroll.view_h);
		if (self.scroll.y > max_y) self.scroll.y = max_y;
	}
}

fn void free_tree_row(FileTreeRow* row) @private {
	if (row.path.ptr) row.path.free(mem);
	if (row.name.ptr) row.name.free(mem);
	*row = { };
}

fn void free_rows(List{FileTreeRow}* rows) @private {
	foreach (&row : *rows) free_tree_row(row);
	rows.clear();
}

fn void replace_string(String* dst, String src) @private {
	if (dst.ptr == src.ptr && dst.len == src.len) return;
	String copy = src.len ? src.copy(mem) : (String) { };
	if (dst.ptr) dst.free(mem);
	*dst = copy;
}
