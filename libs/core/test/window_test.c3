module qbui::window_test @test;
import qbui, qbui::entity, qbui::stub;

struct Pane {
	int clicks;
}

fn void Pane.click(&self, Cx* cx) => self.clicks++;

fn void Pane.render(&self, Cx* cx) {
	cx.@div({ }) {
		cx.box({ .w = 50, .h = 50 }, cx.on_click(&Pane.click));
	};
}

fn void events_reach_the_window_they_name_and_run_ends_with_the_last_window() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Pane} first = entity::create(&app, (Pane) { });
	entity::Handle{Pane} second = entity::create(&app, (Pane) { });

	Stub one = {
		.number = 1,
		.events = {
			{ .kind = POINTER_MOVE, .window = 2, .x = 10, .y = 10 },
			{ .kind = POINTER_DOWN, .window = 2, .x = 10, .y = 10, .button = 1 },
			{ .kind = POINTER_UP, .window = 2, .x = 10, .y = 10, .button = 1 },
			{ .kind = POINTER_MOVE, .window = 9, .x = 10, .y = 10 }, // a window that is gone
			{ .kind = CLOSE, .window = 2 },
			{ .kind = CLOSE, .window = 1 },
		},
	};
	Stub two = { .number = 2 };
	app.set_platform(&one);
	app.add_window(&one, first.index, first.generation);
	app.add_window(&two, second.index, second.generation);
	app.run();

	test::eq(second.get(&app)!!.clicks, 1);
	test::eq(first.get(&app)!!.clicks, 0);
	test::@check(!app.has_windows());
	test::eq(app.windows.len(), 1); // the first window stays, without a surface
}

fn void only_the_window_whose_view_rendered_draws_again() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Pane} first = entity::create(&app, (Pane) { });
	entity::Handle{Pane} second = entity::create(&app, (Pane) { });
	Stub one = { .number = 1 };
	Stub two = { .number = 2 };
	app.set_platform(&one);
	app.add_window(&one, first.index, first.generation);
	app.add_window(&two, second.index, second.generation);

	app.draw();
	test::eq(one.draws, 1);
	test::eq(two.draws, 1);
	first.notify(&app);
	app.draw();
	test::eq(one.draws, 2);
	test::eq(two.draws, 1);
}

struct Leaf {
	int n;
}

fn void Leaf.render(&self, Cx* cx) {
	cx.@div({ }) {
		cx.box({ .w = 10, .h = 10 });
	};
}

struct Holder {
	entity::Handle{Leaf} leaf;
}

fn void Holder.render(&self, Cx* cx) {
	cx.@div({ }) {
		cx.view(self.leaf);
	};
}

fn void a_view_placed_in_another_window_is_linked_again_after_it_renders() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Pane} first = entity::create(&app, (Pane) { });
	entity::Handle{Leaf} leaf = entity::create(&app, (Leaf) { });
	entity::Handle{Holder} holder = entity::create(&app, (Holder) { .leaf = leaf });
	Stub one = { .number = 1 };
	Stub two = { .number = 2 };
	app.add_window(&one, first.index, first.generation);
	Window* w2 = app.add_window(&two, holder.index, holder.generation);
	app.frame();

	leaf.notify(&app);
	app.window = app.windows[0];
	app.frame();
	app.window = w2;
	Element* mount = app.root_tree().first_child;
	test::@check(mount.first_child == app.entities.slots[leaf.index].tree.first_child);
}

fn void closing_a_window_releases_the_view_made_for_it_and_a_reopened_first_window_starts_fresh() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Pane} pane = entity::create(&app, (Pane) { });
	Stub one = { .number = 1 };
	Window* w = app.add_window(&one, pane.index, pane.generation);
	w.owns_root = true;
	w.text_input = true;
	app.close_window(w);
	test::@check(@catch(pane.get(&app)) == entity::STALE_HANDLE);

	entity::Handle{Pane} next = entity::create(&app, (Pane) { });
	Stub two = { .number = 2 };
	Window* again = app.add_window(&two, next.index, next.generation);
	test::@check(again == w && !again.text_input && !again.owns_root);
	app.close_window(again);
	app.close_window(again); // already closed: nothing left to close
}

struct Doc {
	bool dirty;
	int asked;
}

fn void Doc.ask(&self, Cx* cx) {
	self.asked++;
	if (self.asked == 2) cx.close_window(); // the user said: close without saving
}

fn void Doc.render(&self, Cx* cx) {
	cx.set_title("notes.txt");
	cx.set_edited(self.dirty);
	cx.guard_close(self.dirty ? cx.on_click(&Doc.ask) : (On) { });
	cx.box({ .w = 10, .h = 10 });
}

fn void a_guarded_window_asks_its_view_before_closing() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Doc} doc = entity::create(&app, (Doc) { .dirty = true });
	Stub stub = {
		.events = {
			{ .kind = CLOSE, .window = 1 }, // refused: the view only counts it
			{ .kind = REDRAW, .window = 1 },
			{ .kind = QUIT }, // asked again, and this time it closes
			{ .kind = REDRAW, .window = 1 },
		},
	};
	app.set_platform(&stub);
	app.add_window(&stub, doc.index, doc.generation);
	app.frame(); // the view sets its guard as it renders
	app.run();

	test::eq(doc.get(&app)!!.asked, 2);
	test::eq((String)stub.title[:stub.title_len], "notes.txt");
	test::@check(stub.edited);
	test::@check(!app.has_windows());
}

fn void a_close_request_without_a_platform_goes_to_the_guard() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Doc} doc = entity::create(&app, (Doc) { .dirty = true });
	app.set_root(doc);
	app.frame(); // the view sets its guard as it renders

	app.request_close();
	app.frame();
	test::eq(doc.get(&app)!!.asked, 1);
}

struct Closer {
	bool guarded;
	int asked;
}

fn void Closer.ask(&self, Cx* cx) => self.asked++;

fn void Closer.close(&self, Cx* cx) => cx.request_close();

fn void Closer.render(&self, Cx* cx) {
	cx.guard_close(cx.handler(&Closer.ask), when: self.guarded);
	cx.box({ .w = 10, .h = 10 }, cx.on_click(&Closer.close));
}

fn void a_close_request_from_a_handler_goes_to_the_guard_or_closes_the_window() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Closer} closer = entity::create(&app, (Closer) { .guarded = true });
	Stub stub = { .number = 1 };
	app.set_platform(&stub);
	app.add_window(&stub, closer.index, closer.generation);
	app.step();

	app.click(5, 5);
	test::eq(closer.get(&app)!!.asked, 1);
	test::@check(!app.window.close_asked);

	closer.get(&app)!!.guarded = false;
	closer.notify(&app);
	app.step();
	app.click(5, 5);
	test::eq(closer.get(&app)!!.asked, 1);
	test::@check(app.window.close_asked); // run closes it after the frame
}

fn void releasing_a_child_view_draws_the_window_that_showed_it() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Pane} first = entity::create(&app, (Pane) { });
	entity::Handle{Leaf} leaf = entity::create(&app, (Leaf) { });
	entity::Handle{Holder} second = entity::create(&app, (Holder) { leaf });
	Stub one = { .number = 1 };
	Stub two = { .number = 2 };
	app.set_platform(&one);
	app.add_window(&one, first.index, first.generation);
	app.add_window(&two, second.index, second.generation);

	app.draw();
	test::eq(two.draws, 1);
	(void)leaf.release(&app);
	app.draw();
	test::eq(two.draws, 2);
}

fn void a_window_whose_guard_was_released_closes() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Doc} doc = entity::create(&app, (Doc) { .dirty = true });
	Stub stub = { .events = { { .kind = CLOSE, .window = 1 } } };
	app.set_platform(&stub);
	app.add_window(&stub, doc.index, doc.generation);
	app.frame();
	doc.release(&app)!!;
	app.run();
	test::@check(!app.has_windows());
}

struct TitleBar {
	int unused;
}

fn void TitleBar.render(&self, Cx* cx) {
	cx.minimize_window();
	cx.toggle_maximized();
	cx.box({ .w = 10, .h = 10 });
}

fn void a_title_bar_of_the_apps_own_minimizes_and_maximizes_its_window() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{TitleBar} bar = entity::create(&app, (TitleBar) { });
	Stub stub;
	app.set_platform(&stub);
	app.add_window(&stub, bar.index, bar.generation);
	app.frame();

	test::@check(stub.minimized);
	test::@check(stub.maximized);
}
