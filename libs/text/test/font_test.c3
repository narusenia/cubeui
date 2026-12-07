module text::font_test @test;
import text, std::math;

// Downloaded by `mise run fonts`; tests run from the member directory.
const String NOTO = "../../test/fonts/NotoSansJP.ttf";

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

fn void turning_ligatures_off_shapes_fi_as_two_glyphs() {
	foreach (engine : (Engine[]) { HARFBUZZ, text::DEFAULT_ENGINE }) {
		Font f;
		f.load(mem, NOTO, engine: engine)!!;
		defer f.free();

		@pool() {
			test::@check(f.shape("fi", 32, tmem).len == 1);
			f.set_features({ text::feature("liga", 0) });
			test::@check(f.shape("fi", 32, tmem).len == 2);
			f.set_features({ });
			test::@check(f.shape("fi", 32, tmem).len == 1);
		};
	}
}

fn void features_are_four_letter_tags() {
	test::@check(text::feature("liga", 0).tag == 0x6c696761);
	test::@check(text::feature("tnum").value == 1);
}

fn void tabs_reach_the_next_stop_every_four_spaces() {
	foreach (engine : (Engine[]) { HARFBUZZ, text::DEFAULT_ENGINE }) {
		Font f;
		f.load(mem, NOTO, engine: engine)!!;
		defer f.free();

		float space = f.width(" ", 20);
		test::@check(math::abs(f.width("\t", 20) - space * 4) < 0.01f, "a tab at the start fills one stop");
		test::@check(math::abs(f.width("a\t", 20) - space * 4) < 0.01f, "a tab after a letter ends at the same stop");
		if (engine == HARFBUZZ) {
			// CoreText gives the marks clusters of their own
			float marked = f.width("\t\u0300\u0301", 20) - f.width(" \u0300\u0301", 20) + space;
			test::@check(marked < space * 5, "marks after a tab add no stops");
		}
		float stop = space * 4;
		float word = f.width("abcde", 20);
		float tabbed = f.width("abcde\t", 20);
		test::@check(tabbed > word && tabbed <= word + stop + 0.01f, "past the first stop, the next one");
		test::@check(math::abs(tabbed / stop - math::round(tabbed / stop)) < 0.001f, "a tab ends on a stop");
		@pool() {
			Glyph[] glyphs = f.shape("a\tb", 20, tmem);
			test::@check(glyphs.len == 3 && glyphs[1].font == &f, "a tab takes no fallback font");
		};
		f.set_tab_stop(2);
		test::@check(math::abs(f.width("\t", 20) - space * 2) < 0.01f, "a set stop, also for text shaped before");
	}
}

fn void every_engine_reads_the_underline_from_the_font() {
	Font hb;
	hb.load(mem, NOTO, engine: HARFBUZZ)!!;
	defer hb.free();
	Font native;
	native.load(mem, NOTO)!!;
	defer native.free();

	text::Metrics a = hb.metrics(1000);
	text::Metrics b = native.metrics(1000);
	test::@check(a.underline_position < 0 && a.underline_thickness > 0, "below the baseline: %s", a.underline_position);
	test::@check(
		math::abs(a.underline_position - b.underline_position) <= 1,
		"%s against %s",
		a.underline_position,
		b.underline_position
	);
	test::@check(math::abs(a.underline_thickness - b.underline_thickness) <= 1);
}
