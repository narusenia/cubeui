module text::engine_test @test @feat(DARWIN);
import text, std::math;

// The CoreText face against the HarfBuzz one: the same font gives the same metrics and, for a font without optical
// sizes, line widths within WIDTH_TOLERANCE.
const String NOTO = "../../test/fonts/NotoSansJP.ttf";
const float WIDTH_TOLERANCE = 0.005; // of the HarfBuzz width
const String[] SAMPLES = {
	"The quick brown fox jumps over the lazy dog",
	"AVA Wave Toffee office",
	"日本語のテキストを、正しく折り返す。",
	"Mixed 日本語 and English, 123.45",
};

fn void coretext_metrics_match_harfbuzz() {
	Font hb;
	Font ct;
	hb.load(mem, NOTO, engine: HARFBUZZ)!!;
	defer hb.free();
	ct.load(mem, NOTO, engine: CORETEXT)!!;
	defer ct.free();

	test::eq(ct.units_per_em, hb.units_per_em);
	foreach (size : (float[]) { 11, 16, 28 }) {
		Metrics a = hb.metrics(size);
		Metrics b = ct.metrics(size);
		test::eq(b.ascender, a.ascender);
		test::eq(b.descender, a.descender);
		test::eq(b.line_gap, a.line_gap);
	}
}

fn void coretext_widths_match_harfbuzz_within_the_tolerance() {
	Font hb;
	Font ct;
	hb.load(mem, NOTO, engine: HARFBUZZ)!!;
	defer hb.free();
	ct.load(mem, NOTO, engine: CORETEXT)!!;
	defer ct.free();

	foreach (s : SAMPLES) {
		float a = hb.width(s, 16);
		float b = ct.width(s, 16);
		test::@check(math::abs(b - a) <= a * WIDTH_TOLERANCE, "%s: harfbuzz %f, coretext %f", s, a, b);
	}
}

fn void coretext_shapes_missing_characters_with_the_fallback_chain() {
	Font ct;
	ct.load(mem, NOTO, engine: CORETEXT)!!;
	defer ct.free();

	@pool() {
		Glyph[] glyphs = ct.shape("abc مرحبا", 16, tmem);
		foreach (g : glyphs) test::@check(g.id != 0, "missing glyph at byte %d", g.cluster);
		test::@check(glyphs[0].font == &ct);
		test::@check(glyphs[^1].font != &ct, "Arabic comes from a fallback font");
		test::eq(ct.fallback.engine, Engine.CORETEXT);
	};
}

fn void coretext_rasterizes_glyphs_with_ink() {
	Font ct;
	ct.load(mem, NOTO, engine: CORETEXT)!!;
	defer ct.free();

	@pool() {
		Bitmap b = ct.rasterize(ct.shape("日", 32, tmem)[0].id, 32, tmem);
		uint ink;
		foreach (c : b.pixels) ink += c;
		test::@check(b.width > 20 && b.height > 20 && ink > 0, "%dx%d ink %d", b.width, b.height, ink);
	};
}

module text::engine_test_linux @test @feat(LINUX);
import text;

// The FreeType face shapes with HarfBuzz and rasterizes with FreeType, hinted as fontconfig asks (slight on Ubuntu).
const String NOTO = "../../test/fonts/NotoSansJP.ttf";

fn void freetype_shapes_and_measures_like_harfbuzz() {
	Font hb;
	Font ft;
	hb.load(mem, NOTO, engine: HARFBUZZ)!!;
	defer hb.free();
	ft.load(mem, NOTO, engine: FREETYPE)!!;
	defer ft.free();

	test::eq(ft.metrics(16).ascender, hb.metrics(16).ascender);
	test::eq(ft.width("AVA Wave 日本語", 16), hb.width("AVA Wave 日本語", 16));
}

// The most ink in the first row of `b` inside its empty ring.
macro char top_row_ink(Bitmap b) {
	char most;
	foreach (c : b.pixels[(sz)b.width:b.width]) most = max(most, c);
	return most;
}

fn void freetype_snaps_the_top_of_a_stem_to_the_pixel_grid() {
	Font hb;
	Font ft;
	hb.load(mem, NOTO, engine: HARFBUZZ)!!;
	defer hb.free();
	ft.load(mem, NOTO, engine: FREETYPE)!!;
	defer ft.free();

	@pool() {
		uint id = ft.shape("H", 32, tmem)[0].id;
		Bitmap hinted = ft.rasterize(id, 32, tmem);
		Bitmap plain = hb.rasterize(id, 32, tmem);
		test::@check(top_row_ink(hinted) == 255, "hinted top row %d", top_row_ink(hinted));
		test::@check(top_row_ink(plain) < 255, "unhinted top row %d", top_row_ink(plain));
		test::eq(hinted.pixels[0], 0); // the empty ring
	};
}

module text::engine_test_windows @test @feat(WIN32);
import text;

// The DirectWrite face shapes with HarfBuzz and rasterizes with DirectWrite, in grayscale.
const String NOTO = "../../test/fonts/NotoSansJP.ttf";

fn void directwrite_shapes_and_measures_like_harfbuzz() {
	Font hb;
	Font dw;
	hb.load(mem, NOTO, engine: HARFBUZZ)!!;
	defer hb.free();
	dw.load(mem, NOTO, engine: DIRECTWRITE)!!;
	defer dw.free();

	test::eq(dw.metrics(16).ascender, hb.metrics(16).ascender);
	test::eq(dw.width("AVA Wave 日本語", 16), hb.width("AVA Wave 日本語", 16));
}

macro uint ink_of(Font* f, uint id) {
	uint ink;
	@pool() {
		Bitmap b = f.rasterize(id, 32, tmem);
		test::eq(b.pixels[0], 0); // the empty ring
		foreach (c : b.pixels) ink += c;
	};
	return ink;
}

fn void directwrite_rasterizes_a_variable_font_at_its_weight() {
	Font dw;
	dw.load(mem, NOTO, engine: DIRECTWRITE)!!;
	defer dw.free();

	uint id;
	@pool() {
		id = dw.shape("日", 32, tmem)[0].id;
	};
	uint regular = ink_of(&dw, id);
	dw.set_weight(800);
	uint heavy = ink_of(&dw, id);
	test::@check(regular > 0 && heavy > regular * 5 / 4, "ink at 400 %d, at 800 %d", regular, heavy);
}
