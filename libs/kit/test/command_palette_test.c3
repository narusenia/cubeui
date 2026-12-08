module qbui::kit::command_palette_test;
import qbui, qbui::kit, qbui::entity, std::os::env;

struct PaletteHost {
	entity::Handle{kit::CommandPalette} palette;
	sz confirmed_index;
	int confirms;
	int dismissals;
}

fn void PaletteHost.on_confirm(&self, Cx* cx) {
	self.confirmed_index = self.palette.get(cx)!!.chosen;
	self.confirms++;
}

fn void PaletteHost.on_dismiss(&self, Cx* cx) {
	self.dismissals++;
}

fn void PaletteHost.render(&self, Cx* cx) {
	self.palette.on_change(cx, cx.handler(&PaletteHost.on_confirm));
	self.palette.on_dismiss(cx, cx.handler(&PaletteHost.on_dismiss));
	cx.@div({ .flex = COLUMN, .grow = 1 }) {
		cx.text("background");
		cx.view(self.palette);
	};
}

// An app's own look: the kit's, with shorter rows nearer the top of the window.
fn kit::CommandPaletteLook compact_palette(Theme* t) {
	kit::CommandPaletteLook look = kit::command_palette_look(t);
	look.row_height = 24;
	look.top_offset = 20;
	return look;
}

fn void palette_step(App* app) {
	app.frame();
	@pool() {
		Element* root = app.root_tree();
		if (root) qbui::layout(root, 900, 600, &app.fonts);
	};
}

fn void palette_press(App* app, Key key, Modifiers mods = { }) {
	app.key({ .kind = KEY_DOWN, .key = key, .mods = mods });
	app.key({ .kind = KEY_UP, .key = key, .mods = mods });
	palette_step(app);
}

fn void palette_type(App* app, String s) {
	app.text({ .kind = TEXT, .text = s });
	palette_step(app);
}

fn Element* find_palette_text(Element* e, String target) {
	if (!e) return null;
	if (e.text == target) return e;
	for (Element* c = e.first_child; c; c = c.next) {
		Element* found = find_palette_text(c, target);
		if (found) return found;
	}
	return null;
}

struct Highlighted {
	String label;
	sz[4] positions;
	sz count;
}

fn void Highlighted.render(&self, Cx* cx) {
	kit::highlighted_text(cx, self.label, self.positions[:self.count], { 0, 0, 0, 255 }, { 255, 0, 0, 255 }, 13);
}

// The texts of the parts of a highlighted text, separated by '|'.
fn String parts_of(App* app, String text, sz[] positions) {
	Highlighted h = { .label = text, .count = positions.len };
	h.positions[:positions.len] = positions[..];
	entity::Handle{Highlighted} handle = entity::create(app, h);
	app.set_root(handle);
	app.frame();
	DString out;
	out.tinit();
	for (Element* e = app.root_tree().first_child; e; e = e.next) {
		if (out.len()) out.append("|");
		out.append(e.text);
	}
	return out.str_view();
}

module qbui::kit::command_palette_test @test;
import qbui, qbui::kit, qbui::entity, std::os::env;

fn void format_chord_uses_platform_modifiers_and_uppercase_keys() {
	@pool() {
		String save = kit::format_chord("primary+s", tmem);
		String pal = kit::format_chord("primary+shift+p", tmem);
		String raw = kit::format_chord("Custom", tmem);
		if (env::DARWIN) {
			test::eq(save, "⌘S");
			test::eq(pal, "⇧⌘P");
		} else {
			test::eq(save, "Ctrl+S");
			test::eq(pal, "Ctrl+Shift+P");
		}
		test::eq(raw, "Custom");
	};
}

fn void command_palette_filters_navigates_skips_disabled_and_confirms() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;

	entity::Handle{kit::CommandPalette} pal = entity::create(&app, kit::command_palette(&app));
	entity::Handle{PaletteHost} host = entity::create(&app, (PaletteHost) { .palette = pal, .confirmed_index = -1 });
	app.set_root(host);
	palette_step(&app);

	kit::PaletteItem[] items = {
		{ .label = "File: New File", .shortcut = "primary+n" },
		{ .label = "File: Save", .shortcut = "primary+s", .disabled = true },
		{ .label = "File: Save As", .shortcut = "primary+shift+s" },
		{ .label = "View: Toggle Sidebar", .shortcut = "primary+b" },
	};
	Cx cx = { .app = &app, .entity = host.index };
	pal.@change(&cx ; kit::CommandPalette* p) {
		p.open_items(&cx, items, placeholder: "Run a command…");
	};
	palette_step(&app);

	test::@check(pal.get(&app)!!.open);
	test::eq(pal.get(&app)!!.filtered.len(), 4);
	test::eq(pal.get(&app)!!.highlighted, 0);

	// Down skips disabled item 1 ("File: Save") and lands on item 2 ("File: Save As")
	palette_press(&app, DOWN);
	test::eq(pal.get(&app)!!.highlighted, 2);

	// Up wraps/returns to item 0
	palette_press(&app, UP);
	test::eq(pal.get(&app)!!.highlighted, 0);

	// Typing filters live and picks the first enabled match ("File: Save As" since "File: Save" is disabled)
	palette_type(&app, "save");
	test::eq(pal.get(&app)!!.filtered.len(), 2);
	test::eq(pal.get(&app)!!.filtered[pal.get(&app)!!.highlighted].index, 2);

	// Enter confirms and closes the palette
	palette_press(&app, ENTER);
	test::@check(!pal.get(&app)!!.open);
	test::eq(host.get(&app)!!.confirms, 1);
	test::eq(host.get(&app)!!.confirmed_index, 2);
}

fn void command_palette_dismisses_on_escape_and_backdrop_click_and_confirms_on_row_click() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;

	entity::Handle{kit::CommandPalette} pal = entity::create(&app, kit::command_palette(&app));
	entity::Handle{PaletteHost} host = entity::create(&app, (PaletteHost) { .palette = pal, .confirmed_index = -1 });
	app.set_root(host);
	palette_step(&app);

	kit::PaletteItem[] items = {
		{ .label = "src/main.c3", .detail = "src" },
		{ .label = "src/workspace.c3", .detail = "src" },
	};
	Cx cx = { .app = &app, .entity = host.index };

	// Escape dismisses
	pal.@change(&cx ; kit::CommandPalette* p) {
		p.open_items(&cx, items);
	};
	palette_step(&app);
	palette_press(&app, ESCAPE);
	test::@check(!pal.get(&app)!!.open);
	test::eq(host.get(&app)!!.dismissals, 1);

	// Clicking the dimmed backdrop outside the centered 540px panel dismisses
	pal.@change(&cx ; kit::CommandPalette* p) {
		p.open_items(&cx, items);
	};
	palette_step(&app);
	app.pointer({ .kind = POINTER_DOWN, .x = 20, .y = 20, .button = qbui::LEFT_BUTTON, .clicks = 1 });
	app.pointer({ .kind = POINTER_UP, .x = 20, .y = 20, .button = qbui::LEFT_BUTTON });
	palette_step(&app);
	test::@check(!pal.get(&app)!!.open);
	test::eq(host.get(&app)!!.dismissals, 2);

	// Clicking a row confirms that item
	pal.@change(&cx ; kit::CommandPalette* p) {
		p.open_items(&cx, items);
	};
	palette_step(&app);
	Element* row = find_palette_text(app.root_tree(), "src/workspace.c3");
	test::@check(row != null);
	float rx = row.rect.x + row.rect.w / 2;
	float ry = row.rect.y + row.rect.h / 2;
	app.pointer({ .kind = POINTER_DOWN, .x = rx, .y = ry, .button = qbui::LEFT_BUTTON, .clicks = 1 });
	app.pointer({ .kind = POINTER_UP, .x = rx, .y = ry, .button = qbui::LEFT_BUTTON });
	palette_step(&app);
	test::@check(!pal.get(&app)!!.open);
	test::eq(host.get(&app)!!.confirms, 1);
	test::eq(host.get(&app)!!.confirmed_index, 1);
}

fn void command_palette_shows_empty_message_when_nothing_matches() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;

	entity::Handle{kit::CommandPalette} pal = entity::create(&app, kit::command_palette(&app));
	entity::Handle{PaletteHost} host = entity::create(&app, (PaletteHost) { .palette = pal, .confirmed_index = -1 });
	app.set_root(host);
	palette_step(&app);

	Cx cx = { .app = &app, .entity = host.index };
	pal.@change(&cx ; kit::CommandPalette* p) {
		p.open_items(
			&cx,
			{ { .label = "File: Save", .icon = qbui::icon(Lucide.SEARCH) } },
			empty_message: "No matching commands"
		);
	};
	palette_step(&app);
	test::@check(!pal.get(&app)!!.items[0].icon.is_empty());

	palette_type(&app, "zzzz");
	test::eq(pal.get(&app)!!.filtered.len(), 0);
	test::eq(pal.get(&app)!!.highlighted, -1);
	test::@check(find_palette_text(app.root_tree(), "No matching commands") != null);

	// Enter with no matches keeps the palette open without confirming
	palette_press(&app, ENTER);
	test::@check(pal.get(&app)!!.open);
	test::eq(host.get(&app)!!.confirms, 0);
}

fn void command_palette_scrolls_long_lists_to_keep_highlighted_row_visible() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;

	entity::Handle{kit::CommandPalette} pal = entity::create(&app, kit::command_palette(&app));
	entity::Handle{PaletteHost} host = entity::create(&app, (PaletteHost) { .palette = pal, .confirmed_index = -1 });
	app.set_root(host);
	palette_step(&app);

	@pool() {
		kit::PaletteItem[] many = mem::temp_array(kit::PaletteItem, 30);
		for (sz i = 0; i < 30; i++) {
			many[i] = { .label = string::tformat("Item %02d", i) };
		}
		Cx cx = { .app = &app, .entity = host.index };
		pal.@change(&cx ; kit::CommandPalette* p) {
			p.open_items(&cx, many);
		};
		palette_step(&app);

		test::eq(pal.get(&app)!!.highlighted, 0);
		test::@check(pal.get(&app)!!.scroll.y == 0);

		// PageDown moves down a page and scrolls the list to keep the highlighted row in view
		palette_press(&app, PAGE_DOWN);
		palette_press(&app, PAGE_DOWN);
		test::@check(pal.get(&app)!!.highlighted >= 15);
		test::@check(pal.get(&app)!!.scroll.y > 0);

		// Ctrl+P moves up one row on macOS, and is left to the app's menu elsewhere; Enter confirms the highlighted item
		sz before = pal.get(&app)!!.highlighted;
		sz after = env::DARWIN ? before - 1 : before;
		palette_press(&app, (Key)'p', { .ctrl = true });
		test::eq(pal.get(&app)!!.highlighted, after);
		palette_press(&app, ENTER);
		test::eq(host.get(&app)!!.confirmed_index, after);
	};
}

fn void highlighted_text_colors_whole_utf8_characters() {
	App app;
	app.init(mem);
	defer app.free();
	@pool() {
		test::eq(parts_of(&app, "café", { 3 }), "caf|é");
		test::eq(parts_of(&app, "日本語です", { 3, 6 }), "日|本語|です");
		test::eq(parts_of(&app, "aéb", { 0, 1, 3 }), "aéb");
	};
}

fn void an_app_changes_the_row_height_and_offset_of_the_palette_in_its_look() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
	kit::CommandPalette value = kit::command_palette(&app);
	value.look_of = &compact_palette;
	entity::Handle{kit::CommandPalette} pal = entity::create(&app, value);
	entity::Handle{PaletteHost} host = entity::create(&app, (PaletteHost) { .palette = pal, .confirmed_index = -1 });
	app.set_root(host);
	palette_step(&app);

	kit::PaletteItem[] items = { { .label = "First" }, { .label = "Second" } };
	Cx cx = { .app = &app, .entity = host.index };
	pal.@change(&cx ; kit::CommandPalette* p) {
		p.open_items(&cx, items);
	};
	palette_step(&app);

	Element* first = find_palette_text(app.root_tree(), "First").parent.parent;
	Element* second = find_palette_text(app.root_tree(), "Second").parent.parent;
	test::eq(first.rect.h, 24f);
	test::eq(second.rect.y - first.rect.y, 24f);
	test::eq(pal.get(&app)!!.look.row_height, 24f);
	Element* panel = app.root_tree().first_child.next;
	while (panel.first_child && !panel.style.border) panel = panel.first_child;
	test::eq(panel.rect.y, 20f);
}
