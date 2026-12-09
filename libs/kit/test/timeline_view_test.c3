module qbui::kit::timeline_view_test;
import qbui, qbui::entity, qbui::kit;

// A timeline that counts its messages.
struct Host {
	entity::Handle{kit::TimelineView} timeline;
	int changes, commits, seeks;
}

fn void Host.changed(&self, Cx* cx) => self.changes++;

fn void Host.committed(&self, Cx* cx) => self.commits++;

fn void Host.sought(&self, Cx* cx) => self.seeks++;

fn void Host.render(&self, Cx* cx) {
	self.timeline.on_change(cx, cx.handler(&Host.changed));
	self.timeline.on_commit(cx, cx.handler(&Host.committed));
	self.timeline.on_seek(cx, cx.handler(&Host.sought));
	cx.@div({ .flex = COLUMN, .align = START }) {
		cx.view(self.timeline);
	};
}

module qbui::kit::timeline_view_test @test;
import qbui, qbui::entity, qbui::kit;

const float LEFT = 1 + kit::TRACK_HEADER_W + 1; // the border, the headers and the line after them
const float TOP = 1 + kit::RULER; // the border and the ruler
const float SCALE = 50; // pixels a second

fn void clips_move_trim_and_select_by_the_pointer_and_only_those_in_view_are_laid_out() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
	kit::TimelineView tl = kit::timeline_view(
		entity::create(&app, kit::pan_zoom(SCALE, zoom_y: false)),
		frame: 0.1,
		style: { .w = LEFT + 400 + 1, .h = TOP + 2 * kit::TRACK_H + 1 }
	);
	tl.edit.add("a", { .start = 0, .end = 2, .name = "intro" }, { .start = 3, .end = 5, .name = "title" });
	tl.edit.add("many");
	for (int i = 0; i < 5000; i++) tl.edit.tracks[1].clips.push({ .start = i * 1.5, .end = i * 1.5 + 1 });
	Host host = { .timeline = entity::create(&app, tl) };
	entity::Handle{Host} h = entity::create(&app, host);
	app.set_root(h);
	app.step(800, 400);
	kit::TimelineView* t = host.timeline.get(&app)!!;
	Host* got = h.get(&app)!!;
	test::eq(t.drawn, (sz)8); // 8 seconds in view: both clips of "a" and 6 of the 5000

	// a press on the ruler moves the playhead, and Right a frame
	app.click(LEFT + 2.5f * SCALE, 10);
	app.step();
	test::eq_approx(t.edit.playhead, 2.5, delta: 1e-9);
	app.key({ .kind = KEY_DOWN, .key = Key.RIGHT });
	app.step();
	test::eq_approx(t.edit.playhead, 2.6, delta: 1e-9);
	test::eq(got.seeks, 2);

	// a drag of the middle of "intro" by 0.54 s puts its end at 2.54: it snaps to the end of the clip of "many" at 2.5,
	// nearer than the playhead at 2.6
	float y = TOP + kit::TRACK_H / 2;
	app.pointer({ .kind = POINTER_DOWN, .x = LEFT + SCALE, .y = y, .button = qbui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_MOVE, .x = LEFT + SCALE + 27, .y = y });
	app.pointer({ .kind = POINTER_UP, .x = LEFT + SCALE + 27, .y = y, .button = qbui::LEFT_BUTTON });
	app.step();
	test::eq_approx(t.edit.tracks[0].clips[0].start, 0.5, delta: 1e-9);
	test::eq_approx(t.edit.tracks[0].clips[0].end, 2.5, delta: 1e-9);
	test::eq(got.commits, 1);
	test::@check(got.changes >= 1, "a change on the drag");

	// the start of "title" trimmed far left stops at the end of "intro"
	app.pointer({ .kind = POINTER_DOWN, .x = LEFT + 3 * SCALE + 2, .y = y, .button = qbui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_MOVE, .x = LEFT + 3 * SCALE - 60, .y = y });
	app.pointer({ .kind = POINTER_UP, .x = LEFT + 3 * SCALE - 60, .y = y, .button = qbui::LEFT_BUTTON });
	app.step();
	test::eq_approx(t.edit.tracks[0].clips[1].start, 2.5, delta: 1e-9);
	test::eq_approx(t.edit.tracks[0].clips[1].end, 5, delta: 1e-9);
	test::eq(got.commits, 2);

	// a box from 7 s to 7.8 s over both tracks reaches only the clip of "many" from 7.5 s
	app.pointer({ .kind = POINTER_DOWN, .x = LEFT + 7 * SCALE, .y = y, .button = qbui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_MOVE, .x = LEFT + 7.8f * SCALE, .y = y + kit::TRACK_H });
	app.pointer({ .kind = POINTER_UP, .x = LEFT + 7.8f * SCALE, .y = y + kit::TRACK_H, .button = qbui::LEFT_BUTTON });
	app.step();
	test::eq(t.edit.selected(), (sz)1);
	test::eq(t.edit.tracks[1].clips[5].selected, true);
	test::eq(got.commits, 2);
}
