module text::font_test @test;
import text, std::math;

// Downloaded by `mise run fonts`; tests run from the member directory.
const String NOTO = "../assets/fonts/NotoSansJP.ttf";

fn void loads_and_scales_metrics() {
	Font f;
	f.load(mem, NOTO)!!;
	defer f.free();

	test::eq(f.units_per_em, 1000);
	Metrics m = f.metrics(16);
	// Noto Sans JP: hhea ascender 1160, descender -288 font units
	test::@check(math::abs(m.ascender - 18.56) < 0.01, "ascender %f", m.ascender);
	test::@check(math::abs(m.descender + 4.608) < 0.01, "descender %f", m.descender);
	test::eq(f.metrics(32).ascender, m.ascender * 2);
	test::eq(f.width("日", 16), 16); // full-width glyphs advance one em
}

fn void kerning_makes_av_narrower_than_its_letters() {
	Font f;
	f.load(mem, NOTO)!!;
	defer f.free();

	test::@check(f.width("AV", 100) < f.width("A", 100) + f.width("V", 100));
}

fn void japanese_shapes_without_missing_glyphs() {
	Font f;
	f.load(mem, NOTO)!!;
	defer f.free();

	@pool() {
		Glyph[] g = f.shape("日本語のテキスト", 16, tmem);
		test::@check(g.len == 8);
		foreach (x : g) test::@check(x.id != 0);
		test::@check(g[1].cluster == 3); // UTF-8: three bytes per character
	};
}

fn void a_file_that_is_not_a_font_fails() {
	Font f;
	test::eq(@catch(f.load(mem, "test/font_test.c3")), text::FONT_INVALID);
}

macro uint ink(Font* f, uint id) {
	uint sum;
	foreach (c : f.rasterize(id, 32, tmem).pixels) sum += c;
	return sum;
}

fn void heavier_weights_have_more_ink() {
	Font f;
	f.load(mem, NOTO)!!;
	defer f.free();

	@pool() {
		uint id = f.shape("I", 32, tmem)[0].id;
		uint regular = ink(&f, id);

		f.set_weight(900);
		test::@check(ink(&f, id) > regular * 3 / 2);
	};
}

fn void shaping_again_gives_the_same_glyphs_from_the_cache() {
	Font f;
	f.load(mem, NOTO)!!;
	defer f.free();

	@pool() {
		Glyph[] first = f.shape("cached text", 16, tmem);
		Glyph[] again = f.shape("cached text", 16, tmem);
		test::@check(first.ptr != again.ptr, "each call gets its own copy");
		test::eq(first.len, again.len);
		foreach (i, g : first) test::@check(g.id == again[i].id && g.advance == again[i].advance);
		test::@check(f.shape("cached text", 32, tmem)[0].advance == first[0].advance * 2, "sizes are kept apart");
	};
}

fn void a_new_weight_shapes_the_text_again() {
	Font f;
	f.load(mem, NOTO)!!;
	defer f.free();

	float regular = f.width("Weight", 32);
	f.set_weight(900);
	test::@check(f.width("Weight", 32) > regular, "bolder glyphs advance further");
}
