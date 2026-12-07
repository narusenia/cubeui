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

macro void @step(App* app) {
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 400, 300, tmem, &app.fonts);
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

	Element* group = app.root_tree().first_child;
	Element* tab = group.first_child.first_child.next;
	test::@check(tab.first_child.icon != null && group.first_child.first_child.first_child.icon == null);
	float x = tab.rect.x + 5;
	float y = tab.rect.y + 5;
	app.pointer({ .kind = POINTER_DOWN, .x = x, .y = y, .button = qbui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_MOVE, .x = 390, .y = 150 });
	@step(&app); // the drag started: the zones are laid out
	app.pointer({ .kind = POINTER_MOVE, .x = 391, .y = 150 });
	@step(&app); // over the right zone: the right half shows where the tab goes
	Element* preview = app.root_tree().first_child.first_child.next.next;
	test::eq(preview.rect.x, 200f);
	test::eq(preview.rect.w, 200f);
	test::eq(preview.rect.h, 300f);
	app.pointer({ .kind = POINTER_UP, .x = 391, .y = 150, .button = qbui::LEFT_BUTTON });
	@step(&app);
	(void)dock.notify(&app); // as drawing the window does when a measured size changed
	@step(&app);

	kit::Dock* d = dock.get(&app)!!;
	DockNode root = d.nodes[d.root];
	test::@check(root.split && !root.vertical);
	test::eq(d.panels[d.find("editor")].group, root.second);
	Element* split = app.root_tree().first_child;
	test::eq(split.first_child.rect.w, (400f - headless::DOCK_LINE) / 2);
	test::eq(split.first_child.next.next.rect.x, 200f + headless::DOCK_LINE / 2);

	Element* grip = split.last_child;
	test::eq(grip.rect.x, split.first_child.rect.w - 2); // centered on the line, over both panes
	x = grip.rect.x + 2;
	app.pointer({ .kind = POINTER_MOVE, .x = x, .y = 150 });
	@step(&app);
	test::eq(d.hovered, d.root);
	test::eq(app.root_tree().first_child.first_child.next.style.bg, app.theme.focus); // only the line lights up
	app.pointer({ .kind = POINTER_DOWN, .x = x, .y = 150, .button = qbui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_MOVE, .x = x + 40, .y = 150 });
	app.pointer({ .kind = POINTER_UP, .x = x + 40, .y = 150, .button = qbui::LEFT_BUTTON });
	@step(&app);
	test::eq_approx(app.root_tree().first_child.first_child.rect.w, (400f - headless::DOCK_LINE) / 2 + 40, places: 3);
}
