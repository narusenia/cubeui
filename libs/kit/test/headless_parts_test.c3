module qbui::kit::headless_parts_test;
import qbui, qbui::kit::headless;

// Tabs of the app's own: 40 wide boxes with a 10 px square, the kit's selection and closing.
struct Strip {
	headless::TabItem[3] items;
	usz count;
	sz active;
	Scroll scroll;
	int squares; // drawn by the body in the last render
}

fn void Strip.select(&self, Cx* cx, usz index) => self.active = (sz)index;

fn void Strip.close(&self, Cx* cx, usz index) {
	for (usz i = index; i + 1 < self.count; i++) self.items[i] = self.items[i + 1];
	self.count--;
}

fn void Strip.render(&self, Cx* cx) {
	headless::TabStripLook look = {
		.tabs = { .grow = 1 }, // a scroll region takes no width from its tabs
		.tab = { .w = 40 },
		.shown_tab = { .w = 40 },
		.label = { .grow = 1 },
	};
	self.squares = 0;
	headless::@tab_strip(
		cx,
		self.items[:self.count],
		self.active,
		&self.scroll,
		&Strip.select,
		&Strip.close,
		look ; usz index, bool shown
	) {
		self.squares++;
		cx.box({ .w = 10, .h = 10, .bg = shown ? qbui::rgb(0xff0000) : { } });
	};
}

fn void press(App* app, float x, float y, uint button = qbui::LEFT_BUTTON) {
	app.pointer({ .kind = POINTER_DOWN, .x = x, .y = y, .button = button, .clicks = 1 });
	app.pointer({ .kind = POINTER_UP, .x = x, .y = y, .button = button });
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 300, 100, tmem);
	};
}

// A frameless title bar of the app's own: a search box in the middle, and a close button only.
struct Bar {
	int closes;
}

fn void Bar.close(&self, Cx* cx) => self.closes++;

fn void Bar.render(&self, Cx* cx) {
	headless::TitleBarLook look = {
		.bar = { .h = 40 },
		.content = { .grow = 1, .justify = CENTER },
		.close_button = { .w = 40, .h = 40 },
	};
	headless::@title_bar(cx, { .frame = NONE, .on_close = cx.on_click(&Bar.close) }, look) {
		cx.box({ .w = 100, .h = 20 });
	};
}

// A file tree skin of the app's own: rows 10 px tall, each a box as wide as its depth, red for the active file.
fn void bars(headless::FileTree* self, Cx* cx) {
	headless::@file_tree_list(cx, self, { .grow = 1 }, 10 ; sz index) {
		headless::@file_tree_row(cx, self, { .flex = ROW }, index ; headless::FileTreeRow* row, bool active) {
			cx.box({ .w = 10 + row.depth * 10.0f, .h = 10, .bg = active ? qbui::rgb(0xff0000) : { } });
		};
	};
}

fn Element* find_red(Element* e) {
	if (e.style.bg == qbui::rgb(0xff0000)) return e;
	for (Element* c = e.first_child; c; c = c.next) {
		Element* found = find_red(c);
		if (found) return found;
	}
	return null;
}

// A palette skin of the app's own: the search field over rows 20 px tall, each a box red while highlighted.
fn void swatches(headless::CommandPalette* self, Cx* cx) {
	headless::@palette(cx, self, { .grow = 1 }, { .flex = COLUMN, .w = 200 }) {
		cx.view(self.input);
		headless::@palette_list(cx, self, { } ; sz row) {
			headless::@palette_row(cx, self, { .flex = ROW }, row ; headless::PaletteItem* item, bool highlighted) {
				cx.box({ .w = 20, .h = 20, .bg = highlighted ? qbui::rgb(0xff0000) : { } });
			};
		};
	};
}

module qbui::kit::headless_parts_test @test;
import qbui, qbui::kit::headless, qbui::entity, std::io::file, std::io::path;

fn void a_file_tree_with_a_skin_of_its_own_opens_folders_and_chooses_files() {
	@pool() {
		path::Path root = path::temp_directory(tmem)!!.tappend("qbui_kit_headless_tree")!!;
		if (path::exists(root)) (void)path::rmtree(root);
		path::mkdir(root.tappend("lib")!!, recursive: true)!!;
		defer (void)path::rmtree(root);
		file::save(root.tappend("lib", "util.c3")!!, "")!!;

		App app;
		app.init(mem);
		defer app.free();
		headless::FileTree tree = headless::file_tree(root);
		tree.skin = &bars;
		entity::Handle{headless::FileTree} h = entity::create(&app, tree);
		app.set_root(h);
		app.frame();
		@pool() {
			qbui::layout(app.root_tree(), 300, 100, tmem);
		};

		press(&app, 5, 5); // the folder
		test::eq(h.get(&app)!!.rows.len(), 2);
		press(&app, 5, 15); // the file in it
		test::@check(h.get(&app)!!.is_active(1));
		Element* red = find_red(app.root_tree());
		test::@check(red != null, "the body draws the active file");
		test::eq(red.rect.w, 20f); // one level deep
	};
}

fn void a_title_bar_of_the_apps_own_look_drags_around_its_content_and_keeps_its_buttons() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Bar} h = entity::create(&app, (Bar) { });
	app.set_root(h);
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 300, 100, tmem);
	};
	Element* content = app.root_tree().first_child;
	test::eq(content.first_child.rect.x, 80f); // the body's box, centered in the 260 px left of the close button
	test::eq(app.window_area(20, 20), WindowArea.DRAG);
	test::eq(app.window_area(280, 20), WindowArea.NORMAL);
	press(&app, 280, 20);
	test::eq(h.get(&app)!!.closes, 1);
}

fn void a_tab_strip_of_the_apps_own_look_draws_its_tabs_with_a_body_and_keeps_its_behavior() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Strip} h = entity::create(
		&app,
		(Strip) { .items = { { .id = 1 }, { .id = 2 }, { .id = 3 } }, .count = 3 }
	);
	app.set_root(h);
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 300, 100, tmem);
	};
	test::eq(h.get(&app)!!.squares, 3);

	press(&app, 60, 16); // the second tab
	test::eq(h.get(&app)!!.active, 1);
	press(&app, 100, 16, qbui::MIDDLE_BUTTON); // closes the third
	test::eq(h.get(&app)!!.count, (usz)2);
	test::eq(h.get(&app)!!.squares, 2);
}

fn void a_palette_with_a_skin_of_its_own_draws_custom_rows_and_keeps_its_keys() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
	headless::CommandPalette palette = headless::command_palette(&app);
	palette.skin = &swatches;
	entity::Handle{headless::CommandPalette} h = entity::create(&app, palette);
	app.set_root(h);
	Cx cx = { .app = &app, .entity = h.index };
	h.@change(&cx ; headless::CommandPalette* p) {
		p.open_items(&cx, { { .label = "one" }, { .label = "two", .disabled = true }, { .label = "three" } });
	};
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 300, 300, tmem, &app.fonts);
	};
	test::@check(find_red(app.root_tree()) != null, "the first row is highlighted");

	app.key({ .kind = KEY_DOWN, .key = DOWN });
	app.key({ .kind = KEY_UP, .key = DOWN });
	app.frame();
	test::eq(h.get(&app)!!.highlighted, 2); // past the disabled one
	app.key({ .kind = KEY_DOWN, .key = ENTER });
	app.key({ .kind = KEY_UP, .key = ENTER });
	app.frame();
	test::eq(h.get(&app)!!.chosen, 2);
	test::@check(!h.get(&app)!!.open);
}
