module qbui::kit::transcript_test;
import qbui, qbui::entity;

// A chat whose messages are lines of text, `lines[i]` lines each.
struct Chat {
	entity::Handle{kit::Transcript} transcript;
	int[] lines;
	sz count;
	int rendered; // messages rendered in the last render
}

fn void Chat.render(&self, Cx* cx) {
	self.rendered = 0;
	cx.@div({ .flex = COLUMN, .align = START }) {
		// the root fills the window
		cx.@div({ .flex = COLUMN, .w = 300, .h = 200 }) {
			kit::@transcript(cx, self.transcript, self.count ; sz row) {
				self.rendered++;
				for (int i = 0; i < self.lines[row]; i++) cx.box({ .h = 20 });
			};
		};
	};
}

module qbui::kit::transcript_test @test;
import qbui, qbui::entity, std::time;

const String NOTO = "../../test/fonts/NotoSansJP.ttf";

macro entity::Handle{Chat} @open(App* app, int[] lines, sz count) {
	app.init(mem);
	app.load_font(NOTO)!!;
	entity::Handle{Chat} h = entity::create(
		app,
		(Chat) { .transcript = entity::create(app, kit::transcript(40)), .lines = lines, .count = count }
	);
	app.set_root(h);
	app.step();
	app.step();
	return h;
}

macro kit::Transcript* @state(App* app, entity::Handle{Chat} h) => h.get(app)!!.transcript.get(app)!!;

fn void added_content_keeps_the_view_at_the_end_until_the_user_scrolls_up() {
	App app;
	defer app.free();
	int[64] lines;
	foreach (&n : lines) *n = 3; // 60 pixels a message
	entity::Handle{Chat} h = @open(&app, lines[..], 5);
	kit::Transcript* t = @state(&app, h);
	test::@check(t.following);
	test::eq(t.scroll.y, t.scroll.max_y);
	test::@check(t.scroll.max_y > 0, "five messages of 60 overflow 200");

	h.get(&app)!!.count = 6;
	h.get(&app)!!.lines[5] = 10; // a long reply streams in
	h.notify(&app);
	app.step();
	test::eq(t.scroll.y, t.scroll.max_y);
	test::eq(t.scroll.max_y, 5f * 60 + 200 - 200); // five of 60 and one of 200, in a view 200 high

	(void)app.scroll({ .kind = SCROLL, .x = 150, .y = 100, .dy = -100 }); // the wheel up, away from the end
	app.step();
	float kept = t.scroll.y;
	test::@check(kept < t.scroll.max_y);
	h.get(&app)!!.lines[5] = 14;
	h.notify(&app);
	app.step();
	test::@check(!t.following);
	test::eq(t.scroll.y, kept);
	test::@check(qbui::find_text(app.root_tree(), "Latest") != null, "the button back to the end shows");

	app.click_element(qbui::find_text(app.root_tree(), "Latest"));
	app.step();
	test::@check(t.following);
	test::eq(t.scroll.y, t.scroll.max_y);
	test::@check(qbui::find_text(app.root_tree(), "Latest") == null);
}

fn void a_thousand_messages_render_only_those_in_view() {
	App app;
	defer app.free();
	int[1000] lines;
	foreach (&n : lines) *n = 2;
	entity::Handle{Chat} h = @open(&app, lines[..], 1000);
	test::@check(h.get(&app)!!.rendered < 20, "%d rendered", h.get(&app)!!.rendered);
	kit::Transcript* t = @state(&app, h);
	test::eq(t.scroll.max_y, 1000f * 40 - 200);
}

fn void a_view_following_the_end_does_not_render_while_nothing_changes() {
	App app;
	defer app.free();
	int[8] lines;
	foreach (&n : lines) *n = 3;
	entity::Handle{Chat} h = @open(&app, lines[..], 5);
	test::@check(@state(&app, h).following);
	uint before = app.entities.slots[h.index].renders;
	app.step();
	app.step();
	test::eq(app.entities.slots[h.index].renders, before);
}
