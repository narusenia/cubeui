module cubeui::text_test @test;
import cubeui, cubeui::entity, std::io, std::collections::list;

const String NOTO = "../assets/fonts/NotoSansJP.ttf";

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

	entity::create{Note}(&app.entities, { });
	app.frame();
	Element* root = app.root_tree();
	cubeui::layout(root, width, 200, tmem, &app.fonts);
	return cubeui::dump(root, tmem);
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
	entity::create{Note}(&app.entities, { });
	app.frame();

	Element* root = app.root_tree();
	@pool() {
		cubeui::layout(root, 200, 200, tmem, &app.fonts);
		List{Quad} quads;
		quads.tinit();
		cubeui::draw_list(root, &quads, null, &app.fonts, 2);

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
		entity::create{Note}(&app.entities, { });
		app.frame();

		Element* root = app.root_tree();
		cubeui::layout(root, 200, 200, tmem);

		test::@check(root.first_child.rect.h == 0);
	};
}
