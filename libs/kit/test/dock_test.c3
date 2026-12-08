module qbui::kit::dock_test @test;
import qbui, qbui::kit, qbui::kit::headless, qbui::entity, std::encoding::json;

// files | (editor, terminal below it), with outline as a second tab beside files
macro kit::Dock three_groups() {
	kit::Dock d = kit::dock();
	int files = d.add("files", "Files");
	d.add("outline", "Outline");
	int editor = d.add("editor", "Editor");
	int terminal = d.add("terminal", "Terminal");
	d.move(editor, d.panels[files].group, RIGHT);
	d.move(terminal, d.panels[editor].group, BOTTOM);
	return d;
}

fn void a_tab_dropped_on_a_side_splits_the_group_and_an_emptied_group_goes() {
	kit::Dock d = three_groups();
	defer d.free();
	DockNode root = d.nodes[d.root];
	test::@check(root.split && !root.vertical);
	test::eq(d.panels[0].group, root.first);
	test::@check(d.nodes[root.second].split && d.nodes[root.second].vertical);

	int terminal = d.find("terminal");
	d.move(terminal, d.panels[0].group, MIDDLE); // the bottom group is left empty
	root = d.nodes[d.root];
	test::eq(d.panels[terminal].group, root.first);
	test::eq(d.nodes[root.first].shown, terminal);
	test::eq(root.second, d.panels[d.find("editor")].group);
	test::@check(!d.nodes[root.second].split, "the editor's group took its split's place");
}

fn void a_saved_layout_read_back_gives_the_same_docks_splits_and_tabs() {
	kit::Dock d = three_groups();
	defer d.free();
	d.nodes[d.root].share = 0.25;
	String saved = d.save(mem);
	defer saved.free(mem);

	kit::Dock other = kit::dock();
	defer other.free();
	other.add("terminal", "Terminal"); // registered in another order
	other.add("editor", "Editor");
	other.add("outline", "Outline");
	other.add("files", "Files");
	other.add("search", "Search"); // not in the saved layout
	other.load(saved)!!;
	String again = other.save(mem);
	defer again.free(mem);
	test::eq(again.replace(tmem, `"tabs": ["files", "outline", "search"]`, `"tabs": ["files", "outline"]`), saved);
	test::eq(other.nodes[other.root].share, 0.25f);
}

fn void a_layout_that_is_not_one_leaves_the_dock_as_it_was() {
	kit::Dock d = three_groups();
	defer d.free();
	String before = d.save(mem);
	defer before.free(mem);

	test::@error(d.load(`{"split": "diagonal"}`), headless::NOT_A_DOCK_LAYOUT);
	test::@error(d.load(`{"tabs": [`), json::UNEXPECTED_CHARACTER);
	String after = d.save(mem);
	defer after.free(mem);
	test::eq(after, before);
}

struct Window {
	entity::Handle{kit::Dock} dock;
}

fn void Window.render(&self, Cx* cx) {
	kit::@dock(cx, self.dock ; String id) {
		cx.box({ .grow = 1 });
	};
}

// The dock's panes, between its stripes
macro Element* @panes(App* app) => app.root_tree().first_child;

macro void @step(App* app) {
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 400, 300, &app.fonts);
	};
}

fn void dragging_a_tab_to_the_right_edge_of_its_group_splits_it() {
	App app;
	app.init(mem);
	defer app.free();
	kit::Dock value = kit::dock();
	value.add("files", "Files");
	value.add("editor", "Editor", qbui::icon(Lucide.FILE_CODE));
	entity::Handle{kit::Dock} dock = entity::create(&app, value);
	entity::Handle{Window} window = entity::create(&app, (Window) { dock });
	app.set_root(window);
	@step(&app);
	@step(&app); // the group renders again at its laid out size

	Element* group = @panes(&app).first_child;
	Element* tab = group.first_child.first_child.next.next; // after the first tab and its divider
	test::@check(tab.last_child.first_child.icon != null, "the icon is first in the label, under the marker");
	test::@check(group.first_child.first_child.last_child.first_child.icon == null);
	float x = tab.rect.x + 5;
	float y = tab.rect.y + 5;
	app.pointer({ .kind = POINTER_DOWN, .x = x, .y = y, .button = qbui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_MOVE, .x = 390, .y = 150 });
	@step(&app); // the drag started: the zones are laid out
	app.pointer({ .kind = POINTER_MOVE, .x = 391, .y = 150 });
	@step(&app); // over the right zone: the right half shows where the tab goes
	Element* preview = @panes(&app).first_child.first_child.next.next.next; // after the tabs, the rule and the page
	test::eq(preview.rect.x, 200f);
	test::eq(preview.rect.w, 200f);
	test::eq(preview.rect.h, 300f);
	app.pointer({ .kind = POINTER_UP, .x = 391, .y = 150, .button = qbui::LEFT_BUTTON });
	@step(&app);
	dock.notify(&app); // as drawing the window does when a measured size changed
	@step(&app);

	kit::Dock* d = dock.get(&app)!!;
	DockNode root = d.nodes[d.root];
	test::@check(root.split && !root.vertical);
	test::eq(d.panels[d.find("editor")].group, root.second);
	Element* split = @panes(&app).first_child;
	test::eq(split.first_child.rect.w, (400f - headless::DOCK_LINE) / 2);
	test::eq(split.first_child.next.next.rect.x, 200f + headless::DOCK_LINE / 2);

	Element* grip = split.last_child;
	test::eq(grip.rect.x, split.first_child.rect.w - 2); // centered on the line, over both panes
	x = grip.rect.x + 2;
	app.pointer({ .kind = POINTER_MOVE, .x = x, .y = 150 });
	@step(&app);
	test::eq(d.hovered, d.root);
	test::eq(@panes(&app).first_child.first_child.next.style.bg, app.theme.focus); // only the line lights up
	app.pointer({ .kind = POINTER_DOWN, .x = x, .y = 150, .button = qbui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_MOVE, .x = x + 40, .y = 150 });
	app.pointer({ .kind = POINTER_UP, .x = x + 40, .y = 150, .button = qbui::LEFT_BUTTON });
	@step(&app);
	test::eq_approx(@panes(&app).first_child.first_child.rect.w, (400f - headless::DOCK_LINE) / 2 + 40, places: 3);
}

// files on the left of the editor, with a toggle button in the left stripe; output under the editor, toggled on the right
macro kit::Dock @ide() {
	kit::Dock d = kit::dock();
	int editor = d.add_center("editor");
	int files = d.add("files", "Files", qbui::icon(Lucide.FOLDER), LEFT);
	int output = d.add("output", "Output", qbui::icon(Lucide.TERMINAL), RIGHT);
	d.move(files, d.panels[editor].group, LEFT);
	d.move(output, d.panels[editor].group, BOTTOM);
	return d;
}

fn void a_hidden_panel_gives_its_room_away_and_comes_back_where_it_was() {
	kit::Dock d = @ide();
	defer d.free();
	int files = d.find("files");
	int group = d.panels[files].group;
	int split = d.nodes[group].parent;
	d.nodes[split].share = 0.3;

	d.set_hidden(files, true);
	test::@check(!d.showing(files));
	test::@check(d.panels[files].group == group, "it keeps its place");
	d.set_hidden(d.find("editor"), true);
	test::@check(d.showing(d.find("editor")), "the center panel is never hidden");

	String saved = d.save(mem);
	defer saved.free(mem);
	kit::Dock again = @ide();
	defer again.free();
	again.load(saved)!!;
	test::@check(!again.showing(again.find("files")), "hidden stays hidden across launches");

	d.set_hidden(files, false);
	test::@check(d.showing(files));
	test::eq(d.nodes[split].share, 0.3f);
}

fn void a_tab_dropped_in_the_middle_of_the_center_panel_stays_where_it_was() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{kit::Dock} dock = entity::create(&app, @ide());
	kit::Dock* d = dock.get(&app)!!;
	Cx cx = { .app = &app, .entity = dock.index };
	int output = d.find("output");
	int from = d.panels[output].group;
	d.drop(&cx, { d.panels[d.find("editor")].group, MIDDLE }, { dock.index, output });
	test::eq(d.panels[output].group, from);
	d.drop(&cx, { from, LEFT }, { dock.index, d.find("editor") });
	int editor = d.find("editor");
	test::@check(
		d.panels[editor].group != from && d.nodes[from].parent == d.nodes[d.panels[editor].group].parent,
		"the center panel is not dragged"
	);
}

struct Ide {
	entity::Handle{kit::Dock} dock;
}

fn void Ide.render(&self, Cx* cx) {
	kit::@dock(cx, self.dock ; String id) {
		cx.box({ .grow = 1 });
	};
}

fn void a_stripe_button_hides_its_panel_and_the_center_panel_shows_no_tab() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{kit::Dock} dock = entity::create(&app, @ide());
	entity::Handle{Ide} ide = entity::create(&app, (Ide) { dock });
	app.set_root(ide);
	@step(&app);
	dock.notify(&app);
	@step(&app);

	Element* left = app.root_tree().first_child;
	Element* panes = left.next.next; // after the left stripe and its line
	Element* root = panes.first_child; // files | (editor / output)
	Element* editor = root.first_child.next.next.first_child;
	test::@check(editor.first_child.next == null, "the editor group holds its page alone, with no tabs over it");
	test::@check(root.first_child.rect.w > 0);

	Element* button = left.first_child;
	test::@check(button.first_child.icon != null);
	app.pointer({ .kind = POINTER_DOWN, .x = button.rect.x + 4, .y = button.rect.y + 4, .button = qbui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_UP, .x = button.rect.x + 4, .y = button.rect.y + 4, .button = qbui::LEFT_BUTTON });
	@step(&app);
	kit::Dock* d = dock.get(&app)!!;
	test::@check(!d.showing(d.find("files")));
	panes = app.root_tree().first_child.next.next;
	test::@check(panes.first_child.style.flex == COLUMN, "the editor over the output fills the panes");
	test::eq(panes.first_child.rect.w, panes.rect.w);
}

struct Sheets {
	entity::Handle{kit::Dock} dock;
}

fn void Sheets.render(&self, Cx* cx) {
	kit::@dock(cx, self.dock ; String id) {
		cx.box({ .grow = 1, .min_h = id == "editor" ? 100 : 0 }); // an editor taller than DOCK_MIN at the least
	};
}

fn void a_sheet_floats_over_the_panes_until_it_is_pinned_where_it_floats() {
	App app;
	app.init(mem);
	defer app.free();
	kit::Dock value = kit::dock();
	int editor = value.add_center("editor");
	int output = value.add("output", "Output", qbui::icon(Lucide.TERMINAL), RIGHT, sheet: true);
	value.move(output, value.panels[editor].group, RIGHT);
	entity::Handle{kit::Dock} dock = entity::create(&app, value);
	entity::Handle{Sheets} window = entity::create(&app, (Sheets) { dock });
	app.set_root(window);
	@step(&app);
	kit::Dock* d = dock.get(&app)!!;
	Element* panes = app.root_tree().first_child;
	test::@check(
		panes.first_child.first_child.next == null,
		"the sheet takes no room: the editor's page fills the panes"
	);
	test::@check(dock_help::find_popup(app.root_tree()) == null);

	Cx cx = { .app = &app, .entity = dock.index };
	d.toggle(&cx, output);
	test::@check(d.showing(output));
	dock.notify(&app);
	@step(&app);
	panes = app.root_tree().first_child;
	Element* sheet = dock_help::find_popup(app.root_tree());
	test::@check(sheet != null, "it floats as a popup");
	test::eq(sheet.rect.x + sheet.rect.w, panes.rect.x + panes.rect.w); // at the panes' right edge
	test::eq(sheet.rect.h, panes.rect.h);

	d.pin(&cx, output);
	test::@check(d.showing(output) && d.panels[output].pinned);
	d.pinned_size[DockStripe.RIGHT.ordinal] = 200; // narrower than the look's 320, which the 400 wide window squeezes
	String saved = d.save(mem);
	defer saved.free(mem);
	dock.notify(&app);
	@step(&app);
	test::@check(dock_help::find_popup(app.root_tree()) == null, "pinned, it no longer floats");
	panes = app.root_tree().first_child;
	Element* column = panes.first_child.next.next; // after the editor and the line
	test::eq(column.rect.w, 200f); // where the sheet was, taking room now
	test::eq(column.rect.x + column.rect.w, panes.rect.x + panes.rect.w);
	test::eq(panes.first_child.rect.w, panes.rect.w - 200 - headless::DOCK_LINE);

	Element* grip = panes.last_child; // over the line, last so that nothing covers it
	float x = grip.rect.x + 2;
	test::eq(grip.rect.x, column.rect.x - headless::DOCK_LINE - 2); // centered on the line
	app.pointer({ .kind = POINTER_DOWN, .x = x, .y = 100, .button = qbui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_MOVE, .x = x - 40, .y = 100 });
	app.pointer({ .kind = POINTER_UP, .x = x - 40, .y = 100, .button = qbui::LEFT_BUTTON });
	@step(&app);
	test::eq(app.root_tree().first_child.first_child.next.next.rect.w, 240f); // dragged 40 to the left

	d.toggle(&cx, output);
	test::@check(!d.showing(output) && d.panels[output].pinned, "its button hides it and it stays pinned");
	d.toggle(&cx, output);
	d.unpin(&cx, output);
	test::@check(!d.panels[output].pinned && d.showing(output));
	d.load(saved)!!;
	test::@check(d.panels[output].pinned && d.showing(output), "the layout keeps it pinned");
}

// Taller than @step's window, so that a sheet of the look's 240 fits between the stripes on the top and bottom
macro void @step_tall(App* app) {
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 400, 500, &app.fonts);
	};
}

macro void @drag(App* app, float x, float y, float dy) {
	app.pointer({ .kind = POINTER_DOWN, .x = x, .y = y, .button = qbui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_MOVE, .x = x, .y = y + dy });
	app.pointer({ .kind = POINTER_UP, .x = x, .y = y + dy, .button = qbui::LEFT_BUTTON });
	@step_tall(app);
}

fn void sheets_on_the_top_and_bottom_float_across_the_panes_and_pin_into_rows() {
	App app;
	app.init(mem);
	defer app.free();
	kit::Dock value = kit::dock();
	value.add_center("editor");
	int search = value.add("search", "Search", qbui::icon(Lucide.SEARCH), TOP, sheet: true);
	int output = value.add("output", "Output", qbui::icon(Lucide.TERMINAL), BOTTOM, sheet: true);
	entity::Handle{kit::Dock} dock = entity::create(&app, value);
	entity::Handle{Sheets} window = entity::create(&app, (Sheets) { dock });
	app.set_root(window);
	@step_tall(&app);
	kit::Dock* d = dock.get(&app)!!;
	Cx cx = { .app = &app, .entity = dock.index };

	// a column between the side stripes: the top stripe, a line, the panes, a line, the bottom stripe
	Element* middle = app.root_tree().first_child;
	Element* top = middle.first_child;
	Element* panes = top.next.next;
	Element* bottom = panes.next.next;
	test::@check(top.style.flex == ROW && bottom.style.flex == ROW, "the stripes on the top and bottom are rows");
	test::eq(top.next.rect.h, headless::DOCK_LINE);
	test::eq(top.first_child.rect.y, top.rect.y + app.theme.space); // `px` and `py` swapped
	test::eq(bottom.rect.y + bottom.rect.h, 500f);
	test::eq(panes.rect.w, 400f);

	d.toggle(&cx, output);
	dock.notify(&app);
	@step_tall(&app);
	Element* sheet = dock_help::find_popup(app.root_tree());
	test::@check(sheet != null, "it floats as a popup");
	test::eq(sheet.rect.x, panes.rect.x);
	test::eq(sheet.rect.w, panes.rect.w);
	test::eq(sheet.rect.h, 240f); // the look's sheet height
	test::eq(sheet.rect.y + sheet.rect.h, panes.rect.y + panes.rect.h); // at the panes' bottom edge

	d.toggle(&cx, search);
	test::@check(d.showing(search) && !d.showing(output), "one sheet floats at a time");
	dock.notify(&app);
	@step_tall(&app);
	sheet = dock_help::find_popup(app.root_tree());
	test::eq(sheet.rect.y, panes.rect.y); // at the panes' top edge
	test::eq(sheet.rect.w, panes.rect.w);
	test::eq(sheet.rect.h, 240f);
	d.close_sheet(&cx);

	d.pin(&cx, output);
	dock.notify(&app);
	@step_tall(&app);
	test::@check(dock_help::find_popup(app.root_tree()) == null, "pinned, it no longer floats");
	panes = app.root_tree().first_child.first_child.next.next;
	Element* rows = panes.first_child; // the editor, the line and the sheet, one above the other
	Element* row = rows.first_child.next.next;
	test::eq(row.rect.h, 240f);
	test::eq(row.rect.w, panes.rect.w);
	test::eq(row.rect.y + row.rect.h, panes.rect.y + panes.rect.h);
	test::eq(rows.first_child.rect.h, panes.rect.h - 240 - headless::DOCK_LINE); // the editor gave it room

	Element* grip = rows.last_child; // over the line, last so that nothing covers it
	test::eq(grip.rect.y, row.rect.y - headless::DOCK_LINE - 2); // centered on the line
	test::eq(grip.rect.w, panes.rect.w);
	@drag(&app, 200, grip.rect.y + 2, -40);
	rows = app.root_tree().first_child.first_child.next.next.first_child;
	test::eq(rows.first_child.next.next.rect.h, 280f); // dragged 40 up
	for (int i = 0; i < 2; i++) {
		// the panes keep their height, so a second drag finds the same limit
		@drag(&app, 200, rows.last_child.rect.y + 2, -1000);
		rows = app.root_tree().first_child.first_child.next.next.first_child;
		test::eq(rows.first_child.next.next.rect.h, panes.rect.h - headless::DOCK_LINE - headless::DOCK_MIN);
		test::eq(rows.first_child.rect.h, headless::DOCK_MIN);
		bottom = app.root_tree().first_child.last_child;
		test::eq(bottom.rect.y + bottom.rect.h, 500f); // the bottom stripe stays in the window
	}

	d.pinned_size[DockStripe.BOTTOM.ordinal] = 100;
	d.pin(&cx, search);
	dock.notify(&app);
	@step_tall(&app);
	rows = app.root_tree().first_child.first_child.next.next.first_child;
	row = rows.first_child;
	test::eq(row.rect.y, panes.rect.y); // the sheet on the top, over the line and the editor
	test::eq(row.rect.h, 240f);
	test::eq(row.next.next.rect.y, panes.rect.y + 240 + headless::DOCK_LINE);
	test::eq(row.next.next.rect.h, panes.rect.h - 340 - 2 * headless::DOCK_LINE);
	@drag(&app, 200, row.rect.y + row.rect.h + 1, 30);
	test::eq(app.root_tree().first_child.first_child.next.next.first_child.first_child.rect.h, 270f); // dragged down

	String saved = d.save(mem);
	defer saved.free(mem);
	d.unpin(&cx, search);
	d.unpin(&cx, output);
	test::@check(!d.panels[search].pinned && !d.panels[output].pinned);
	d.load(saved)!!;
	test::@check(d.panels[search].pinned && d.showing(search), "the layout keeps the top sheet pinned");
	test::@check(d.panels[output].pinned && d.showing(output), "and the bottom one");
}

fn void documents_open_in_the_editor_group_and_closing_the_last_shows_the_center_panel() {
	kit::Dock d = @ide();
	defer d.free();
	int editor = d.find("editor");
	int area = d.panels[editor].group;
	String path = "src/a.c3".copy(mem);
	int a = d.open(path, "a.c3", detail: "src");
	path.free(mem); // the dock keeps a copy
	int b = d.open("src/b.c3", "b.c3");
	test::eq(d.panels[a].group, area);
	test::eq(d.panels[b].group, area);
	test::eq(d.nodes[area].shown, b);
	test::eq(d.active, b);
	test::eq(d.find("src/a.c3"), a);
	test::eq(d.open("src/a.c3", "a.c3"), a); // open already: shown again
	test::eq(d.nodes[area].shown, a);

	d.remove(a);
	test::eq(d.find("src/a.c3"), -1);
	test::eq(d.nodes[area].shown, b);
	test::eq(d.active, b);
	d.remove(d.find("files")); // tool panels are not removed
	test::@check(d.find("files") >= 0);
	d.remove(b);
	test::eq(d.panels[editor].group, area);
	test::eq(d.nodes[area].shown, editor);
	test::eq(d.active, -1);
	test::eq(d.open("src/c.c3", "c.c3"), a);
}

fn void a_document_dragged_to_a_side_splits_the_editor_area_and_dragged_back_joins_it() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{kit::Dock} dock = entity::create(&app, @ide());
	kit::Dock* d = dock.get(&app)!!;
	Cx cx = { .app = &app, .entity = dock.index };
	int editor = d.find("editor");
	int area = d.panels[editor].group;
	int a = d.open("a", "a.c3");
	int b = d.open("b", "b.c3");

	d.drop_document(&cx, { area, RIGHT }, { dock.index, b });
	int right = d.panels[b].group;
	test::@check(right != area && d.nodes[right].parent == d.nodes[area].parent, "side by side");
	test::eq(d.nodes[area].shown, a);
	test::eq(d.panels[editor].group, area);
	int c = d.open("c", "c.c3");
	test::eq(d.panels[c].group, right);

	d.drop(&cx, { right, MIDDLE }, { dock.index, d.find("output") });
	test::@check(d.panels[d.find("output")].group != right, "tool panels do not join an editor group");
	d.drop_document(&cx, { d.panels[d.find("files")].group, MIDDLE }, { dock.index, a });
	d.drop_document(&cx, { d.panels[d.find("files")].group, RIGHT }, { dock.index, a });
	test::eq(d.panels[a].group, area);

	d.drop_document(&cx, { right, MIDDLE }, { dock.index, a });
	test::eq(d.panels[a].group, right);
	test::eq(d.panels[editor].group, right);
	test::@check(!d.nodes[area].live, "the emptied group goes");
	test::eq(d.nodes[right].shown, a);

	d.remove(a);
	d.remove(b);
	d.remove(c);
	test::eq(d.panels[editor].group, right);
	test::eq(d.nodes[right].shown, editor);
}

fn void a_saved_layout_keeps_the_split_editor_area_of_the_documents_open_before_loading() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{kit::Dock} dock = entity::create(&app, @ide());
	kit::Dock* d = dock.get(&app)!!;
	Cx cx = { .app = &app, .entity = dock.index };
	d.open("a", "a.c3");
	int b = d.open("b", "b.c3");
	d.drop_document(&cx, { d.panels[d.find("editor")].group, BOTTOM }, { dock.index, b });
	String saved = d.save(mem);
	defer saved.free(mem);

	kit::Dock again = @ide();
	defer again.free();
	again.open("b", "b.c3");
	again.open("a", "a.c3");
	again.load(saved)!!;
	String read = again.save(mem);
	defer read.free(mem);
	test::eq(read, saved);
	test::eq(again.active, again.find("a"));

	kit::Dock bare = @ide(); // the app opens no documents: the editor area is one group again
	defer bare.free();
	bare.load(saved)!!;
	int editor = bare.find("editor");
	test::eq(bare.nodes[bare.panels[editor].group].shown, editor);
	DockNode* split = &bare.nodes[bare.nodes[bare.panels[editor].group].parent];
	test::@check(split.vertical, "the editor over the output, as before");
}

fn void loading_a_layout_keeps_the_active_document_unless_the_layout_shows_another() {
	kit::Dock d = @ide();
	defer d.free();
	int a = d.open("a", "a.c3");
	int b = d.open("b", "b.c3");
	String shows_a = d.save(mem); // b is shown last, so a's group shows b: swap that for a
	defer shows_a.free(mem);
	kit::Dock bare = @ide();
	defer bare.free();
	String no_documents = bare.save(mem);
	defer no_documents.free(mem);

	d.load(no_documents)!!;
	test::eq(d.active, b);
	test::@check(d.showing(b));
	d.activate(a);
	test::eq(d.active, a);
	test::@check(d.showing(a) && !d.showing(b));
	d.activate(b);
	d.load(shows_a.treplace(`"shown": "b"`, `"shown": "a"`))!!;
	test::eq(d.active, a);
}

struct Editors {
	entity::Handle{kit::Dock} dock;
	int closed;
	int asked;
}

fn void Editors.render(&self, Cx* cx) {
	self.dock.on_close(cx, cx.handler(&Editors.close_document));
	kit::@dock(cx, self.dock ; String id) {
		cx.box({ .grow = 1 });
	};
}

// The app is asked, then closes it, as after asking to save it.
fn void Editors.close_document(&self, Cx* cx) {
	self.asked++;
	self.dock.@change(cx ; kit::Dock* d) {
		self.closed = d.closing;
		d.remove(d.closing);
	};
}

fn void the_close_button_and_a_middle_click_ask_the_app_to_close_a_document() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
	kit::Dock value = kit::dock(); // the editor area alone, wide enough for both tabs
	value.add_center("editor");
	int a = value.open("a", "a.c3", qbui::icon(Lucide.FILE_CODE), "src");
	int b = value.open("b", "b.c3");
	value.panels[b].modified = true;
	entity::Handle{kit::Dock} dock = entity::create(&app, value);
	entity::Handle{Editors} window = entity::create(&app, (Editors) { .dock = dock, .closed = -1 });
	app.set_root(window);
	@step(&app);
	dock.notify(&app);
	@step(&app);

	Element* title = dock_help::find_text(app.root_tree(), "a.c3");
	test::@check(title.parent.first_child.icon != null, "its icon first");
	test::@check(dock_help::find_text(app.root_tree(), "src") != null, "the detail after the title");
	Element* modified = dock_help::find_text(app.root_tree(), "b.c3").parent.first_child;
	test::eq(modified.style.bg, app.theme.primary);

	Element* close = dock_help::find_text(app.root_tree(), "b.c3").parent.last_child;
	dock_help::click(&app, close, qbui::LEFT_BUTTON);
	test::eq(window.get(&app)!!.closed, b);
	kit::Dock* d = dock.get(&app)!!;
	test::eq(d.find("b"), -1);

	d.rename(a, "renamed.c3", "lib", "lib/renamed.c3");
	dock.notify(&app);
	@step(&app);
	test::eq(d.find("lib/renamed.c3"), a);
	test::@check(dock_help::find_text(app.root_tree(), "lib") != null);
	dock_help::click(&app, dock_help::find_text(app.root_tree(), "renamed.c3"), qbui::MIDDLE_BUTTON);
	test::eq(window.get(&app)!!.asked, 2);
	test::eq(d.find("lib/renamed.c3"), -1);
	test::eq(d.nodes[d.panels[d.find("editor")].group].shown, d.find("editor"));
}

struct TabMenus {
	entity::Handle{kit::Dock} dock;
	int asked;
	int panel;
}

fn void TabMenus.render(&self, Cx* cx) {
	self.dock.on_menu(cx, cx.handler(&TabMenus.tab_menu));
	kit::@dock(cx, self.dock ; String id) {
		cx.box({ .grow = 1 });
	};
}

fn void TabMenus.tab_menu(&self, Cx* cx) {
	self.asked++;
	self.panel = self.dock.get(cx)!!.menu_panel;
}

fn void a_right_click_on_a_documents_tab_asks_the_app_for_its_menu() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
	kit::Dock value = kit::dock();
	value.add_center("editor");
	value.open("a", "a.c3");
	int b = value.open("b", "b.c3");
	entity::Handle{kit::Dock} dock = entity::create(&app, value);
	entity::Handle{TabMenus} window = entity::create(&app, (TabMenus) { .dock = dock, .panel = -1 });
	app.set_root(window);
	@step(&app);
	dock.notify(&app);
	@step(&app);

	kit::Dock* d = dock.get(&app)!!;
	int shown = d.nodes[d.panels[b].group].shown;
	dock_help::click(&app, dock_help::find_text(app.root_tree(), "b.c3"), qbui::RIGHT_BUTTON);
	test::eq(window.get(&app)!!.asked, 1);
	test::eq(window.get(&app)!!.panel, b);
	test::eq(d.nodes[d.panels[b].group].shown, shown); // the menu does not show another document
	d.remove(b);
	test::eq(d.menu_panel, -1);
}

struct Switcher {
	entity::Handle{kit::Dock} dock;
	int changes;
	int seen; // dock.active when the last change came
}

fn void Switcher.render(&self, Cx* cx) {
	self.dock.on_change(cx, cx.handler(&Switcher.switched));
	kit::@dock(cx, self.dock ; String id) {
		cx.box({ .grow = 1 });
	};
}

fn void Switcher.switched(&self, Cx* cx) {
	self.changes++;
	self.seen = self.dock.get(cx)!!.active;
}

fn void clicking_another_documents_tab_sends_on_change_and_opening_from_code_does_not() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
	kit::Dock value = kit::dock();
	value.add_center("editor");
	int a = value.open("a", "a.c3");
	value.open("b", "b.c3");
	entity::Handle{kit::Dock} dock = entity::create(&app, value);
	entity::Handle{Switcher} window = entity::create(&app, (Switcher) { .dock = dock, .seen = -1 });
	app.set_root(window);
	@step(&app);
	dock.notify(&app);
	@step(&app);

	dock_help::click(&app, dock_help::find_text(app.root_tree(), "a.c3"), qbui::LEFT_BUTTON);
	test::eq(window.get(&app)!!.changes, 1);
	test::eq(window.get(&app)!!.seen, a);
	dock_help::click(&app, dock_help::find_text(app.root_tree(), "a.c3"), qbui::LEFT_BUTTON);
	test::eq(window.get(&app)!!.changes, 1); // the active tab again changes nothing

	dock.@change(&app ; d) {
		d.open("c", "c.c3");
	};
	@step(&app);
	test::eq(window.get(&app)!!.changes, 1); // a document opened from code
}

fn void dragging_a_documents_tab_to_the_right_edge_puts_it_beside_the_others() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
	kit::Dock value = kit::dock();
	value.add_center("editor");
	value.open("a", "a.c3");
	int b = value.open("b", "b.c3");
	entity::Handle{kit::Dock} dock = entity::create(&app, value);
	entity::Handle{Window} window = entity::create(&app, (Window) { dock });
	app.set_root(window);
	@step(&app);
	dock.notify(&app);
	@step(&app);

	Element* tab = dock_help::find_text(app.root_tree(), "b.c3").parent.parent;
	app.pointer({ .kind = POINTER_DOWN, .x = tab.rect.x + 5, .y = tab.rect.y + 5, .button = qbui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_MOVE, .x = 390, .y = 150 });
	@step(&app); // the drag started: the zones are laid out
	app.pointer({ .kind = POINTER_MOVE, .x = 391, .y = 150 });
	@step(&app);
	app.pointer({ .kind = POINTER_UP, .x = 391, .y = 150, .button = qbui::LEFT_BUTTON });
	@step(&app);

	kit::Dock* d = dock.get(&app)!!;
	DockNode root = d.nodes[d.root];
	test::@check(root.split && !root.vertical);
	test::eq(d.panels[b].group, root.second);
	test::eq(d.panels[d.find("a")].group, root.first);
}

fn void an_editor_group_with_many_documents_scrolls_its_tabs_sideways() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
	kit::Dock value = kit::dock();
	value.add_center("editor");
	for (int i = 0; i < 20; i++) {
		@pool() {
			value.open(string::tformat("%d", i), "document.c3");
		};
	}
	entity::Handle{kit::Dock} dock = entity::create(&app, value);
	entity::Handle{Window} window = entity::create(&app, (Window) { dock });
	app.set_root(window);
	@step(&app);
	dock.notify(&app);
	@step(&app);

	kit::Dock* d = dock.get(&app)!!;
	DockNode* group = &d.nodes[d.panels[0].group];
	test::@check(group.scroll.max_x > 0);
	test::eq(group.scroll.view_w, 400f);
}

struct FieldIde {
	entity::Handle{kit::Dock} dock;
	entity::Handle{kit::TextField} field;
}

fn void FieldIde.render(&self, Cx* cx) {
	kit::@dock(cx, self.dock ; String id) {
		if (id == "editor") {
			cx.view(self.field);
		} else {
			cx.box({ .grow = 1 });
		}
	};
}

fn void a_focused_field_keeps_the_focus_when_a_sibling_panel_hides_and_the_split_moves() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{kit::Dock} dock = entity::create(&app, @ide());
	entity::Handle{kit::TextField} field = entity::create(&app, kit::text_field("a"));
	entity::Handle{FieldIde} ide = entity::create(&app, (FieldIde) { dock, field });
	app.set_root(ide);
	@step(&app);
	field.focus(&app);
	@step(&app);
	test::@check(field.focused(&app));

	kit::Dock* d = dock.get(&app)!!;
	d.set_hidden(d.find("files"), true);
	dock.notify(&app);
	@step(&app);
	Element* focused = app.focused_element(app.root_tree());
	test::@check(focused && focused.entity == field.index, "the field keeps the focus with the files hidden");
	d.set_hidden(d.find("files"), false);
	d.set_hidden(d.find("output"), true);
	dock.notify(&app);
	@step(&app);
	app.text({ .kind = TEXT, .text = "b" });
	@step(&app);
	test::eq(field.get(&app)!!.text(), "ab");
	test::@check(field.focused(&app));
}

struct ShortTabs {
	entity::Handle{kit::Dock} dock;
}

fn void ShortTabs.render(&self, Cx* cx) {
	kit::@dock(cx, self.dock, look_of: &dock_help::short_tabs ; String id) {
		cx.box({ .grow = 1 });
	};
}

fn void an_app_changes_the_height_and_titles_of_the_tabs_in_the_dock_look() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
	entity::Handle{kit::Dock} dock = entity::create(&app, three_groups());
	entity::Handle{ShortTabs} window = entity::create(&app, (ShortTabs) { dock });
	app.set_root(window);
	@step(&app);

	Element* title = dock_help::find_text(app.root_tree(), "Files");
	test::eq(title.style.font_size, 10f);
	Element* tab = title.parent.parent;
	test::eq(tab.rect.h, 24f);
}

module qbui::kit::dock_help;
import qbui, qbui::kit;

// An app's own look: the kit's, with lower tab strips and smaller titles, set through the tab strip look it holds.
fn kit::DockLook short_tabs(Theme* t) {
	kit::DockLook look = kit::dock_look(t);
	look.strip.h = 24;
	look.title.font_size = 10;
	look.shown_title.font_size = 10;
	return look;
}

fn Element* find_popup(Element* e) {
	for (Element* c = e.first_child; c; c = c.next) {
		if (c.popup) return c;
		if (Element* p = find_popup(c)) return p;
	}
	return null;
}

fn Element* find_text(Element* e, String text) {
	if (e.text == text) return e;
	for (Element* c = e.first_child; c; c = c.next) {
		if (Element* found = find_text(c, text)) return found;
	}
	return null;
}

// Press and let go of `button` over the middle of `e`, then render and lay out again.
fn void click(App* app, Element* e, uint button) {
	float x = e.rect.x + e.rect.w / 2;
	float y = e.rect.y + e.rect.h / 2;
	app.pointer({ .kind = POINTER_DOWN, .x = x, .y = y, .button = button, .clicks = 1 });
	app.pointer({ .kind = POINTER_UP, .x = x, .y = y, .button = button });
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 400, 300, &app.fonts);
	};
}
