module qbui::kit::loading_test;
import qbui;

// Shows the indicators while `loading`, then a finished line.
struct Waiting {
	bool loading;
	float progress;
}

fn void Waiting.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN, .w = 300 }) {
		if (self.loading) {
			kit::shimmer(cx, "Thinking…");
			kit::skeleton(cx, { .w = 200, .h = 12 });
			kit::spinner(cx);
			kit::pulse_dots(cx);
		} else {
			cx.text("Done");
		}
		kit::progress_bar(cx, self.progress, { .w = 200 });
		kit::progress_ring(cx, self.progress);
	};
}

module qbui::kit::loading_test @test;
import qbui, qbui::entity, std::time, std::collections::list;

const String NOTO = "../../test/fonts/NotoSansJP.ttf";

fn void a_shimmer_moves_its_band_and_renders_frames_only_while_shown() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	app.set_time((Duration)0);
	entity::Handle{Waiting} h = entity::create(&app, (Waiting) { .loading = true });
	app.set_root(h);
	app.step();
	Element* text = qbui::find_text(app.root_tree(), "Thinking…");
	test::eq(text.runs.len, "Thinking…".utf8_codepoints()); // a run for each character, the ellipsis one
	Color first = text.runs[0].color;
	test::@check(app.entities.slots[h.index].dirty, "the next frame is asked for");

	app.set_time(kit::SHIMMER_PERIOD / 2);
	app.step();
	text = qbui::find_text(app.root_tree(), "Thinking…");
	test::@check(text.runs[0].color != first || text.runs[4].color != first, "the band moved");

	h.get(&app)!!.loading = false;
	h.notify(&app);
	app.step();
	test::@check(!app.entities.slots[h.index].dirty, "no frames once it is gone");
}

fn void a_progress_bar_fills_its_share_of_the_width_clamped() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	entity::Handle{Waiting} h = entity::create(&app, (Waiting) { .progress = 0.25 });
	app.set_root(h);
	app.step();
	Element* track = qbui::find_text(app.root_tree(), "Done").next;
	test::eq(track.rect.w, 200f);
	test::eq(track.first_child.rect.w, 50f);

	h.get(&app)!!.progress = 3;
	h.notify(&app);
	app.step();
	track = qbui::find_text(app.root_tree(), "Done").next;
	test::eq(track.first_child.rect.w, 200f);
}

fn void a_progress_ring_draws_its_track_and_more_of_the_arc_as_it_fills() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	entity::Handle{Waiting} h = entity::create(&app, (Waiting) { });
	app.set_root(h);
	sz[2] quads;
	foreach (i, float progress : { 0, 0.5 }) {
		h.get(&app)!!.progress = progress;
		h.notify(&app);
		app.step();
		@pool() {
			List{Quad} out;
			out.tinit();
			qbui::draw_list(app.root_tree(), &out, fonts: &app.fonts);
			quads[i] = out.len();
		};
	}
	test::@check(quads[0] > 0, "the track draws when empty");
	test::@check(quads[1] > quads[0], "half full adds the arc");
}
