module qbui::view_test @test;
import qbui, qbui::entity, qbui::view_parts, std::collections::list;

struct Badge {
	int clicks;
	int renders;
}

fn void Badge.update(&self, Cx* cx, int msg) {
	self.clicks += msg;
}

fn void Badge.render(&self, Cx* cx) {
	self.renders++;
	cx.@div({ .h = 20, .grow = 1, .bg = qbui::rgb(0x336699) }, cx.on_click(entity::current{Badge}(cx), 1)) {
	};
}

struct Page {
	entity::Handle{Badge} badge;
	int mounts; // how many times render places the badge
	int renders;
}

// A 10 px header, then the badge, in a row so the badge's grow reaches the page.
fn void Page.render(&self, Cx* cx) {
	self.renders++;
	cx.@div({ .flex = COLUMN }) {
		cx.@div({ .h = 10 }) {
		};
		cx.@div({ .flex = ROW }) {
			cx.@div({ .w = 30 }) {
			};
			for (int i = 0; i < self.mounts; i++) cx.view(self.badge);
		};
	};
}

// The badge is created first, so the page is the root only because nothing places it.
macro Page* @open(App* app, int mounts = 1) {
	app.init(mem);
	entity::Handle{Badge} badge = entity::create(app, { });
	entity::Handle{Page} page = entity::create(app, { .badge = badge, .mounts = mounts });
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 200, 100);
	};
	return page.get(app)!!;
}

macro Element* mount(App* app) => app.root_tree().last_child.last_child;

fn void a_child_view_is_laid_out_and_clicked_inside_the_parent() {
	App app;
	defer app.free();
	Page* page = @open(&app);

	Element* badge = mount(&app);
	test::eq(badge.rect.y, 10);
	test::eq(badge.rect.h, 20);
	test::eq(badge.rect.w, 170); // its own grow fills the row beside the 30 px box

	app.pointer({ .kind = POINTER_DOWN, .button = qbui::LEFT_BUTTON, .x = 100, .y = 15 });
	app.pointer({ .kind = POINTER_UP, .button = qbui::LEFT_BUTTON, .x = 100, .y = 15 });
	app.frame();
	test::eq(page.badge.get(&app)!!.clicks, 1);
}

fn void parent_and_child_render_independently() {
	App app;
	defer app.free();
	Page* page = @open(&app);
	Badge* badge = page.badge.get(&app)!!;

	page.badge.notify(&app);
	app.frame();
	test::eq(badge.renders, 2);
	test::eq(page.renders, 1);

	Cx cx = { .app = &app, .entity = (uint)app.root_entity() };
	entity::current{Page}(&cx).notify(&app);
	app.frame();
	test::eq(badge.renders, 2);
	test::eq(page.renders, 2);
	test::eq(mount(&app).style.h, 20); // the new mount shows the badge's last tree
}

fn void a_released_child_draws_nothing() {
	App app;
	defer app.free();
	Page* page = @open(&app);

	page.badge.release(&app)!!;
	Element* gone = mount(&app); // looking at the tree links it again
	test::eq(gone.style.h, 0);
	test::@check(!gone.first_child);
	test::@check(!gone.on);
}

fn void a_child_placed_twice_shows_once() {
	App app;
	defer app.free();
	@open(&app, 2);

	Element* row = app.root_tree().last_child;
	test::eq(row.first_child.next.style.h, 20);
	test::eq(row.last_child.style.h, 0);
	test::@check(app.warned_view_twice);
}

struct Holder {
	entity::Handle{Page} page;
}

fn void Holder.render(&self, Cx* cx) {
	cx.@div({ }) {
		cx.view(self.page);
	};
}

fn void a_view_shown_on_its_own_again_takes_back_its_children() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Badge} badge = entity::create(&app, { });
	entity::Handle{Page} page = entity::create(&app, { .badge = badge, .mounts = 1 });
	entity::create{Holder}(&app, { .page = page });
	app.frame();

	app.set_root(page); // the holder's mount still adopted the page's children
	app.frame();
	Element* root = app.root_tree();
	for (Element* c = root.first_child; c; c = c.next) test::@check(c.parent == root, "a child points elsewhere");
}

struct Spark {
	int draws;
}

fn void Spark.draw(&self, Canvas* c) => self.draws++;

fn void Spark.render(&self, Cx* cx) => cx.canvas({ .w = 20, .h = 10 }, &Spark.draw);

struct Frame {
	entity::Handle{Spark} spark;
}

fn void Frame.render(&self, Cx* cx) {
	cx.@div({ }) {
		cx.view(self.spark);
	};
}

fn void a_child_view_whose_root_is_a_canvas_keeps_it_in_the_mount() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Spark} spark = entity::create(&app, (Spark) { });
	entity::Handle{Frame} frame = entity::create(&app, (Frame) { .spark = spark });
	app.frame();

	Element* mount = app.root_tree().first_child;
	test::@check(mount.canvas != null);
}

struct Plain {
	int unused;
}

fn void Plain.render(&self, Cx* cx) => cx.canvas({ .w = 20, .h = 10 }, &view_parts::squares, 3);

fn void a_canvas_draws_with_a_function_of_no_entity_and_its_argument() {
	App app;
	app.init(mem);
	defer app.free();
	entity::create{Plain}(&app, (Plain) { });
	app.frame();
	Element* root = app.root_tree();
	qbui::layout(root, 100, 100, &app.fonts);
	@pool() {
		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(root, &quads, fonts: &app.fonts);
		test::eq(quads.len(), 3);
	};
}

struct Colored {
	int unused;
}

fn void Colored.render(&self, Cx* cx) {
	TextRun[] runs = { { .start = 0, .end = 2, .color = qbui::rgb(0xff0000) } };
	cx.styled_text("ab", runs);
}

struct ColoredFrame {
	entity::Handle{Colored} colored;
}

fn void ColoredFrame.render(&self, Cx* cx) {
	cx.@div({ }) {
		cx.view(self.colored);
	};
}

fn void a_child_view_whose_root_is_styled_text_keeps_its_runs_in_the_mount() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Colored} colored = entity::create(&app, (Colored) { });
	entity::Handle{ColoredFrame} frame = entity::create(&app, (ColoredFrame) { colored });
	app.set_root(frame);
	app.frame();

	Element* mount = app.root_tree().first_child;
	test::eq(mount.runs.len, 1);
}

fn void a_click_message_is_copied_out_of_the_element_arena_when_queued() {
	App app;
	defer app.free();
	Page* page = @open(&app);

	app.pointer({ .kind = POINTER_DOWN, .button = qbui::LEFT_BUTTON, .x = 100, .y = 15 });
	app.pointer({ .kind = POINTER_UP, .button = qbui::LEFT_BUTTON, .x = 100, .y = 15 });
	test::eq(app.messages.len(), 1);
	test::@check(app.messages[0].msg != mount(&app).on.click.msg);
	test::eq(*(int*)app.messages[0].msg, 1);
}

module qbui::view_parts;
import qbui;

// Draws `n` squares along the top, from a function of no entity.
fn void squares(Canvas* c, int n) {
	for (int i = 0; i < n; i++) c.rect((float)i * 4, 0, 3, 3, { 255, 0, 0, 255 });
}
