module qbui::text_test @test;
import qbui, qbui::entity, std::io, std::collections::list;

const String NOTO = "../../test/fonts/NotoSansJP.ttf";

struct Note {
	int unused;
}
fn void Note.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN, .p = 4, .align = START }) {
		cx.text("日本語の文章です。");
	};
}

macro String @dump_at(float width) {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	app.fonts.size = 16; // the sizes below are for 16 px text

	entity::create{Note}(&app, { });
	app.frame();
	Element* root = app.root_tree();
	qbui::layout(root, width, 200, &app.fonts);
	return qbui::dump(root, tmem);
}

fn void narrower_boxes_wrap_into_more_lines() {
	@pool() {
		// a 16 px line of Noto Sans JP is 23.168 px high; the box offers width - 8
		String wide = @dump_at(200);
		String narrow = @dump_at(16 * 4 + 8);

		String expected_wide = "div 0,0 200x200 column align=START p=4  @text_test.c3:10\n"
			"  text 4,4 143x23.168 \"日本語の文章です。\"  @text_test.c3:11\n";
		String expected_narrow = "div 0,0 72x200 column align=START p=4  @text_test.c3:10\n"
			"  text 4,4 64x69.504 \"日本語の文章です。\"  @text_test.c3:11\n";

		if (wide != expected_wide) io::printn(wide);
		if (narrow != expected_narrow) io::printn(narrow);
		test::eq(wide, expected_wide);
		// 日本語の / 文章です / 。 may not start a line, so す。 moves down
		test::eq(narrow, expected_narrow);
	};
}

fn void each_inked_glyph_becomes_one_atlas_quad() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	entity::create{Note}(&app, { });
	app.frame();

	Element* root = app.root_tree();
	@pool() {
		qbui::layout(root, 200, 200, &app.fonts);
		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(root, &quads, null, &app.fonts, 2);

		test::@check(quads.len() == 9, "%d quads", quads.len());
		foreach (q : quads) {
			test::@check(q.params[3] == 1 && q.uv[2] > 0);
			test::@check(q.bounds[0] >= 4 && q.bounds[1] >= 4 - 1);
		}
		test::@check(app.fonts.atlas.rasterized == 9); // at 32 px for the 2x scale
	};
}

fn void without_a_font_text_takes_no_room() {
	@pool() {
		App app;
		app.init(mem);
		defer app.free();
		entity::create{Note}(&app, { });
		app.frame();

		Element* root = app.root_tree();
		qbui::layout(root, 200, 200);

		test::@check(root.first_child.rect.h == 0);
	};
}

struct Styled {
	int unused;
}

fn void Styled.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN, .align = START, .color = qbui::rgb(0xff0000), .font_size = 32, .line_height = 2 }) {
		cx.text("あ");
		cx.@div({ .font_size = 8 }) {
			cx.text("あ", { .color = qbui::rgb(0x0000ff), .line_height = 1 });
		};
	};
}

fn void text_takes_unset_values_from_its_ancestors() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	entity::create{Styled}(&app, { });
	app.frame();

	@pool() {
		Element* root = app.root_tree();
		qbui::layout(root, 200, 200, &app.fonts);
		Element* big = root.first_child;
		Element* small = big.next.first_child;

		test::eq(big.text_size(), 32);
		test::@check(big.text_color() == qbui::rgb(0xff0000));
		test::eq(big.rect.h, 64); // two times the font size
		test::eq(small.text_size(), 8);
		test::@check(small.text_color() == qbui::rgb(0x0000ff));
		test::eq(small.rect.h, 8);

		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(root, &quads, null, &app.fonts, 1);
		test::eq(quads[0].background[0], 1); // red, from the root
		// the glyph sits near the middle of its 64 px line: the extra space is split above and below
		float center = quads[0].bounds[1] + quads[0].bounds[3] / 2;
		test::@check(center > 24 && center < 40, "glyph center %f", center);
	};
}

struct Cut {
	int unused;
}
fn void Cut.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN, .w = 72, .align = START }) {
		cx.text("日本語の文章です。", { .ellipsis = true, .nowrap = true }); // ellipsis wins
		cx.text("日本", { .ellipsis = true });
	};
}

fn void text_that_does_not_fit_ends_with_an_ellipsis() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	app.fonts.size = 16; // the sizes below are for 16 px text
	entity::create{Cut}(&app, { });
	app.frame();

	Element* root = app.root_tree();
	@pool() {
		qbui::layout(root, 200, 200, &app.fonts);
		Element* cut = root.first_child;
		Element* whole = cut.next;
		test::eq(cut.rect.w, 72);
		test::eq(cut.rect.h, whole.rect.h); // one line
		test::eq(whole.rect.w, 32);

		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(root, &quads, null, &app.fonts, 2);
		// 72 px holds three 16 px characters and the ellipsis, then the two of the short text
		test::eq(quads.len(), 4 + 2);
		foreach (q : quads) test::@check(
			q.bounds[0] + q.bounds[2] <= 72,
			"a glyph reaches %f",
			q.bounds[0] + q.bounds[2]
		);
	};
}

struct Clamped {
	int unused;
}

fn void Clamped.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN, .w = 72, .align = START }) {
		// eleven 16 px characters: 72 px holds four a line, so three lines; two are kept
		cx.text("日本語の文章をここに書く", { .max_lines = 2 });
		cx.text("日本語", { .max_lines = 2 });
	};
}

fn void wrapped_text_stops_at_max_lines_with_an_ellipsis() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	app.fonts.size = 16;
	entity::create{Clamped}(&app, { });
	app.frame();

	Element* root = app.root_tree();
	@pool() {
		qbui::layout(root, 200, 200, &app.fonts);
		Element* clamped = root.first_child;
		Element* brief = clamped.next;
		test::eq(clamped.rect.h, brief.rect.h * 2);

		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(clamped, &quads, null, &app.fonts, 2);
		// four characters on the first line; three and the ellipsis on the second
		test::eq(quads.len(), 4 + 3 + 1);
	};
}

struct TwoFonts {
	FontId bold;
}

fn void TwoFonts.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN, .align = START }) {
		cx.text("Same", { .nowrap = true });
		cx.@div({ .font = self.bold }) {
			cx.text("Same", { .nowrap = true }); // the font is inherited
		};
	};
}

fn void an_added_font_sets_text_apart_and_keeps_its_own_glyphs() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	FontId bold = app.add_font(NOTO, 700)!!;
	test::eq(bold, (FontId)1);
	entity::create{TwoFonts}(&app, { .bold = bold });
	app.frame();

	@pool() {
		qbui::layout(app.root_tree(), 400, 200, &app.fonts);
		Element* regular = app.root_tree().first_child;
		Element* heavy = regular.next.first_child;
		test::gt(heavy.rect.w, regular.rect.w);

		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(app.root_tree(), &quads, null, &app.fonts, 1);
		// "S" of each line: the same glyph id, rasterized apart into different places of one atlas
		test::ne(quads[0].uv[0] + quads[0].uv[1] * 10000, quads[4].uv[0] + quads[4].uv[1] * 10000);
	};
}

struct RunFonts {
	FontId bold;
}

fn void RunFonts.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN, .align = START }) {
		cx.text("SameSame", { .nowrap = true });
		cx.styled_text("SameSame", { { .start = 4, .end = 8, .font = self.bold } }, { .nowrap = true });
	};
}

fn void a_run_with_a_font_of_its_own_is_measured_and_drawn_in_it() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	FontId bold = app.add_font(NOTO, 700)!!;
	entity::create{RunFonts}(&app, { .bold = bold });
	app.frame();

	@pool() {
		qbui::layout(app.root_tree(), 400, 200, &app.fonts);
		Element* plain = app.root_tree().first_child;
		Element* styled = plain.next;
		test::gt(styled.rect.w, plain.rect.w);

		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(app.root_tree(), &quads, null, &app.fonts, 1);
		// the first "S" of each line in the loaded font, the second "S" of the styled line in the bold one
		test::eq(quads[0].uv, quads[8].uv);
		test::eq(quads[4].uv, quads[0].uv);
		test::ne(quads[12].uv[0] + quads[12].uv[1] * 10000, quads[0].uv[0] + quads[0].uv[1] * 10000);
	};
}

struct Padded {
	int unused;
}
fn void Padded.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN, .align = START }) {
		cx.text("Tab", { .pl = 20, .pt = 10 });
	};
}

fn void text_draws_inside_its_padding() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	entity::create{Padded}(&app, { });
	app.frame();

	Element* root = app.root_tree();
	@pool() {
		qbui::layout(root, 200, 200, &app.fonts);
		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(root, &quads, null, &app.fonts, 1);
		test::eq(quads.len(), 3);
		foreach (q : quads) test::@check(q.bounds[0] >= 19 && q.bounds[1] >= 10, "glyph at %s", q.bounds);
	};
}

struct Squiggly {
	int unused;
}
fn void Squiggly.render(&self, Cx* cx) {
	cx.styled_text(
		"abcd",
		{
			{ .start = 0, .end = 2, .wavy = true, .underline_color = { 255, 0, 0, 255 } },
			{ .start = 2, .end = 4, .underline = true, .underline_color = { 0, 0, 255, 255 } }
		},
		{ .color = { 0, 0, 0, 255 } }
	);
}

fn void a_wavy_underline_is_a_chain_of_segments_in_the_underline_color() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	entity::create{Squiggly}(&app, { });
	app.frame();

	Element* root = app.root_tree();
	@pool() {
		qbui::layout(root, 200, 200, &app.fonts);
		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(root, &quads, null, &app.fonts, 1);
		int segments;
		float right;
		bool straight;
		foreach (q : quads) {
			if (q.params[3] == 4) {
				segments++;
				test::eq(q.background[0], 1f);
				test::@check(q.bounds[2] >= q.bounds[0], "drawn left to right");
				if (q.bounds[2] > right) right = q.bounds[2];
			} else if (q.params[3] == 0 && q.background[2] == 1f) {
				straight = true;
				test::@check(q.bounds[0] >= right - 0.01f, "the straight one starts where the wavy one ends");
			}
		}
		test::@check(segments > 4, "%d segments", segments);
		test::@check(straight, "a straight underline in its own color");
	};
}

fn void a_font_file_that_cannot_load_is_an_error_and_leaks_nothing() {
	App app;
	app.init(mem);
	defer app.free();
	test::@check(!@ok(app.add_font("no such font.ttf")), "added a missing font");
}

fn void overlay_run_splits_crossed_runs_and_fills_the_gaps() {
	Color red = qbui::rgb(0xff0000);
	Color blue = qbui::rgb(0x0000ff);
	Color yellow = qbui::rgb(0xffff00);
	List{TextRun} runs;
	defer runs.free();
	runs.push({ .start = 0, .end = 4, .color = red });
	runs.push({ .start = 6, .end = 10, .color = blue, .underline = true });

	qbui::overlay_run(&runs, { .start = 2, .end = 8, .background = yellow });

	TextRun[] expected = {
		{ .start = 0, .end = 2, .color = red },
		{ .start = 2, .end = 4, .color = red, .background = yellow },
		{ .start = 4, .end = 6, .background = yellow },
		{ .start = 6, .end = 8, .color = blue, .background = yellow, .underline = true },
		{ .start = 8, .end = 10, .color = blue, .underline = true },
	};
	test::eq(runs.len(), expected.len);
	foreach (i, run : expected) {
		test::eq(runs[i].start, run.start);
		test::eq(runs[i].end, run.end);
		test::eq(runs[i].color.b, run.color.b);
		test::eq(runs[i].color.r, run.color.r);
		test::eq(runs[i].background.a, run.background.a);
		test::eq(runs[i].underline, run.underline);
	}
	assert(qbui::is_sorted(runs.array_view()));

	qbui::overlay_run(&runs, { .start = 12, .end = 14, .wavy = true });
	qbui::overlay_run(&runs, { .start = 3, .end = 3, .wavy = true });
	test::eq(runs.len(), 6);
	assert(runs[5].wavy && runs[5].start == 12);
	foreach (run : runs.array_view()[:5]) assert(!run.wavy);

	// a font replaces the font under the overlay only; a run without one keeps its own
	runs.clear();
	runs.push({ .start = 0, .end = 4, .font = 2 });
	qbui::overlay_run(&runs, { .start = 2, .end = 6, .font = 3 });
	qbui::overlay_run(&runs, { .start = 0, .end = 1, .underline = true });
	test::eq(runs.len(), 4);
	test::eq((int)runs[0].font, 2);
	test::eq((int)runs[1].font, 2);
	test::eq((int)runs[2].font, 3);
	test::eq((int)runs[3].font, 3);
}

fn void a_handler_sets_tab_stops_and_adds_fonts_through_its_cx() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	Cx cx = { .app = &app };

	cx.set_tab_stop(0, 2);
	test::eq(app.fonts.get(0).tab_stop, 2f);
	assert(@catch(cx.add_system_font("No Such Font Anywhere")));
}
