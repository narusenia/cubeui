module qbui::kit::file_tree_test;
import qbui, qbui::kit, qbui::entity, std::io::file, std::io::path;

struct TreeHost {
	entity::Handle{kit::FileTree} tree;
	String opened;
	int opens;
	String menu; // the path whose row was right-clicked last
}

fn void TreeHost.free(&self) {
	if (self.opened.ptr) self.opened.free(mem);
	if (self.menu.ptr) self.menu.free(mem);
}

fn void TreeHost.on_tree_menu(&self, Cx* cx) {
	if (self.menu.ptr) self.menu.free(mem);
	self.menu = self.tree.get(cx)!!.menu_path.copy(mem);
}

fn void TreeHost.on_tree_open(&self, Cx* cx) {
	String sel = self.tree.get(cx)!!.selected_path;
	if (self.opened.ptr) self.opened.free(mem);
	self.opened = sel.len ? sel.copy(mem) : (String) { };
	self.opens++;
}

fn void TreeHost.render(&self, Cx* cx) {
	self.tree.on_change(cx, cx.handler(&TreeHost.on_tree_open));
	self.tree.on_menu(cx, cx.handler(&TreeHost.on_tree_menu));
	cx.@div({ .flex = COLUMN, .grow = 1 }) {
		cx.view(self.tree);
	};
}

fn Element* find_tree_text(Element* e, String target) {
	if (!e) return null;
	if (e.text == target) return e;
	for (Element* c = e.first_child; c; c = c.next) {
		Element* found = find_tree_text(c, target);
		if (found) return found;
	}
	return null;
}

fn void tree_step(App* app) {
	app.frame();
	@pool() {
		Element* root = app.root_tree();
		if (root) qbui::layout(root, 300, 400, &app.fonts);
	};
}

fn void click_tree_label(App* app, String label, uint button = qbui::LEFT_BUTTON) {
	Element* found = find_tree_text(app.root_tree(), label);
	test::@check(found != null, "tree label %s not found", label);
	float x = found.rect.x + found.rect.w / 2;
	float y = found.rect.y + found.rect.h / 2;
	app.pointer({ .kind = POINTER_DOWN, .x = x, .y = y, .button = button, .clicks = 1 });
	app.pointer({ .kind = POINTER_UP, .x = x, .y = y, .button = button });
	tree_step(app);
}

// An app's rule: skip build output, show everything else.
fn bool skip_build(void* data, kit::FileTreeRow* row) => row.is_dir && row.name == "build";

// An app's marks: a modified file in red with an "M", read from the app's state.
fn kit::FileDecor mark_modified(void* data, kit::FileTreeRow* row) {
	if (row.name != *(String*)data) return { };
	return { .color = qbui::rgb(0xff0000), .badge = "M" };
}

// An app's own look: the kit's, with shorter rows.
fn kit::FileTreeLook short_rows(Theme* t) {
	kit::FileTreeLook look = kit::file_tree_look(t);
	look.row_height = 20;
	return look;
}

module qbui::kit::file_tree_test @test;
import qbui, qbui::kit, qbui::entity, std::io::file, std::io::path;

fn void a_file_tree_puts_folders_before_files_and_skips_git() {
	@pool() {
		path::Path root = path::temp_directory(tmem)!!.tappend("qbui_kit_tree_sort")!!;
		if (path::exists(root)) (void)path::rmtree(root);
		path::mkdir(root, recursive: true)!!;
		defer (void)path::rmtree(root);

		path::mkdir(root.tappend("z_dir")!!)!!;
		path::mkdir(root.tappend("A_dir")!!)!!;
		path::mkdir(root.tappend(".git")!!)!!;
		file::save(root.tappend("b.txt")!!, "b")!!;
		file::save(root.tappend("A.c3")!!, "a")!!;
		file::save(root.tappend(".DS_Store")!!, "junk")!!;

		kit::FileTree ft = kit::file_tree(root);
		defer ft.free();

		test::eq(ft.rows.len(), 4);
		test::eq(ft.rows[0].name, "A_dir");
		test::@check(ft.rows[0].is_dir);
		test::eq(ft.rows[1].name, "z_dir");
		test::@check(ft.rows[1].is_dir);
		test::eq(ft.rows[2].name, "A.c3");
		test::@check(!ft.rows[2].is_dir);
		test::eq(ft.rows[3].name, "b.txt");
		test::@check(!ft.rows[3].is_dir);
	};
}

fn void a_file_tree_opens_and_closes_nested_folders() {
	@pool() {
		path::Path root = path::temp_directory(tmem)!!.tappend("qbui_kit_tree_fold")!!;
		if (path::exists(root)) (void)path::rmtree(root);
		path::mkdir(root.tappend("src", "nested")!!, recursive: true)!!;
		defer (void)path::rmtree(root);

		file::save(root.tappend("README.md")!!, "readme")!!;
		file::save(root.tappend("src", "main.c3")!!, "main")!!;
		file::save(root.tappend("src", "nested", "deep.c3")!!, "deep")!!;

		kit::FileTree ft = kit::file_tree(root);
		defer ft.free();

		test::eq(ft.rows.len(), 2);
		test::eq(ft.rows[0].name, "src");
		test::eq(ft.rows[1].name, "README.md");

		test::@check(ft.toggle(0));
		test::eq(ft.rows.len(), 4);
		test::@check(ft.rows[0].expanded);
		test::eq(ft.rows[1].name, "nested");
		test::eq(ft.rows[1].depth, 1);
		test::eq(ft.rows[2].name, "main.c3");
		test::eq(ft.rows[2].depth, 1);
		test::eq(ft.rows[3].name, "README.md");
		test::eq(ft.rows[3].depth, 0);

		test::@check(ft.toggle(1));
		test::eq(ft.rows.len(), 5);
		test::eq(ft.rows[2].name, "deep.c3");
		test::eq(ft.rows[2].depth, 2);

		test::@check(!ft.toggle(2));

		test::@check(ft.toggle(0));
		test::eq(ft.rows.len(), 2);
		test::@check(!ft.rows[0].expanded);
		test::eq(ft.rows[1].name, "README.md");
	};
}

fn void a_click_opens_a_folder_or_sends_the_file_it_chose() {
	@pool() {
		path::Path root = path::temp_directory(tmem)!!.tappend("qbui_kit_tree_click")!!;
		if (path::exists(root)) (void)path::rmtree(root);
		path::mkdir(root.tappend("lib")!!, recursive: true)!!;
		defer (void)path::rmtree(root);

		path::Path file_path = root.tappend("lib", "util.c3")!!;
		file::save(file_path, "module util;\n")!!;

		App app;
		app.init(mem);
		defer app.free();
		app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
		entity::Handle{kit::FileTree} tree = entity::create(&app, kit::file_tree(root));
		entity::Handle{TreeHost} host = entity::create(&app, (TreeHost) { .tree = tree });
		app.set_root(host);
		tree_step(&app);

		click_tree_label(&app, "lib");
		test::eq(tree.get(&app)!!.rows.len(), 2);
		test::eq(host.get(&app)!!.opens, 0);

		click_tree_label(&app, "util.c3");
		test::eq(host.get(&app)!!.opens, 1);
		test::eq(host.get(&app)!!.opened, (String)file_path);
		test::eq(tree.get(&app)!!.active_path, (String)file_path);

		click_tree_label(&app, "lib");
		test::eq(tree.get(&app)!!.rows.len(), 1);
	};
}

fn void files_get_an_icon_by_their_extension() {
	test::eq(kit::file_icon("main.c3").svg, Lucide.FILE_CODE.svg);
	test::eq(kit::file_icon("project.json").svg, Lucide.FILE_BRACES.svg);
	test::eq(kit::file_icon("mise.toml").svg, Lucide.FILE_COG.svg);
	test::eq(kit::file_icon("README.md").svg, Lucide.FILE_TEXT.svg);
	test::eq(kit::file_icon("logo.png").svg, Lucide.FILE_IMAGE.svg);
	test::eq(kit::file_icon("Makefile").svg, Lucide.FILE.svg);
	test::eq(kit::file_icon(".gitignore").svg, Lucide.FILE.svg);
}

fn void an_app_changes_the_row_height_in_the_look_without_a_skin() {
	@pool() {
		path::Path root = path::temp_directory(tmem)!!.tappend("qbui_kit_tree_look")!!;
		if (path::exists(root)) (void)path::rmtree(root);
		path::mkdir(root, recursive: true)!!;
		defer (void)path::rmtree(root);
		file::save(root.tappend("a.c3")!!, "a")!!;
		file::save(root.tappend("b.c3")!!, "b")!!;

		App app;
		app.init(mem);
		defer app.free();
		app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
		kit::FileTree ft = kit::file_tree(root);
		ft.look_of = &short_rows;
		entity::Handle{kit::FileTree} tree = entity::create(&app, ft);
		entity::Handle{TreeHost} host = entity::create(&app, (TreeHost) { .tree = tree });
		app.set_root(host);
		tree_step(&app);

		Element* a = find_tree_text(app.root_tree(), "a.c3").parent;
		Element* b = find_tree_text(app.root_tree(), "b.c3").parent;
		test::eq(a.rect.h, 20);
		test::eq(b.rect.y - a.rect.y, 20);
		test::eq(tree.get(&app)!!.row_height, 20);
	};
}

fn void a_refresh_reads_the_folders_again_and_keeps_the_open_ones_open() {
	@pool() {
		path::Path root = path::temp_directory(tmem)!!.tappend("qbui_kit_tree_refresh")!!;
		if (path::exists(root)) (void)path::rmtree(root);
		path::mkdir(root.tappend("src", "nested")!!, recursive: true)!!;
		defer (void)path::rmtree(root);
		file::save(root.tappend("src", "a.c3")!!, "a")!!;
		file::save(root.tappend("old.txt")!!, "old")!!;

		kit::FileTree ft = kit::file_tree(root);
		defer ft.free();
		test::@check(ft.toggle(0)); // src
		ft.set_active((String)root.tappend("src", "a.c3")!!);
		test::eq(ft.rows.len(), 4);

		file::save(root.tappend("src", "b.c3")!!, "b")!!;
		file::save(root.tappend("new.txt")!!, "new")!!;
		file::delete(root.tappend("old.txt")!!)!!;
		test::@check(ft.refresh());

		test::eq(ft.rows.len(), 5);
		test::eq(ft.rows[0].name, "src");
		test::@check(ft.rows[0].expanded);
		test::eq(ft.rows[1].name, "nested");
		test::@check(!ft.rows[1].expanded);
		test::eq(ft.rows[2].name, "a.c3");
		test::eq(ft.rows[3].name, "b.c3");
		test::eq(ft.rows[4].name, "new.txt");
		test::@check(ft.is_active(2));
	};
}

fn void an_app_rule_replaces_the_entries_skipped_by_default() {
	@pool() {
		path::Path root = path::temp_directory(tmem)!!.tappend("qbui_kit_tree_ignore")!!;
		if (path::exists(root)) (void)path::rmtree(root);
		path::mkdir(root.tappend("build")!!, recursive: true)!!;
		path::mkdir(root.tappend(".git")!!)!!;
		defer (void)path::rmtree(root);
		file::save(root.tappend("main.c3")!!, "main")!!;

		kit::FileTree ft = kit::file_tree(root);
		defer ft.free();
		test::eq(ft.rows.len(), 2); // build and main.c3; .git skipped by default

		ft.ignore_of = &skip_build;
		test::@check(ft.refresh());
		test::eq(ft.rows.len(), 2);
		test::eq(ft.rows[0].name, ".git");
		test::eq(ft.rows[1].name, "main.c3");
	};
}

fn void a_right_click_on_a_row_asks_the_app_for_its_menu() {
	@pool() {
		path::Path root = path::temp_directory(tmem)!!.tappend("qbui_kit_tree_menu")!!;
		if (path::exists(root)) (void)path::rmtree(root);
		path::mkdir(root.tappend("lib")!!, recursive: true)!!;
		defer (void)path::rmtree(root);

		App app;
		app.init(mem);
		defer app.free();
		app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
		entity::Handle{kit::FileTree} tree = entity::create(&app, kit::file_tree(root));
		entity::Handle{TreeHost} host = entity::create(&app, (TreeHost) { .tree = tree });
		app.set_root(host);
		tree_step(&app);

		click_tree_label(&app, "lib", qbui::RIGHT_BUTTON);
		test::eq(host.get(&app)!!.menu, (String)root.tappend("lib")!!);
		test::@check(!tree.get(&app)!!.rows[0].expanded, "a right click does not open the folder");
	};
}

fn void the_app_marks_rows_with_a_color_and_a_badge() {
	@pool() {
		path::Path root = path::temp_directory(tmem)!!.tappend("qbui_kit_tree_decor")!!;
		if (path::exists(root)) (void)path::rmtree(root);
		path::mkdir(root, recursive: true)!!;
		defer (void)path::rmtree(root);
		file::save(root.tappend("a.c3")!!, "a")!!;
		file::save(root.tappend("b.c3")!!, "b")!!;

		App app;
		app.init(mem);
		defer app.free();
		app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
		String modified = "b.c3";
		kit::FileTree ft = kit::file_tree(root);
		ft.decor_of = &mark_modified;
		ft.hook_data = &modified;
		entity::Handle{kit::FileTree} tree = entity::create(&app, ft);
		entity::Handle{TreeHost} host = entity::create(&app, (TreeHost) { .tree = tree });
		app.set_root(host);
		tree_step(&app);

		Element* b = find_tree_text(app.root_tree(), "b.c3");
		test::eq(b.style.color, qbui::rgb(0xff0000));
		test::eq(b.next.text, "M");
		test::eq(b.next.style.color, qbui::rgb(0xff0000));
		Element* a = find_tree_text(app.root_tree(), "a.c3");
		test::eq(a.style.color, app.theme.text);
		test::@check(a.next == null, "an unmarked row has no badge");
	};
}
