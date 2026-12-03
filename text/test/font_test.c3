module text::font_test @test;
import text;

// shortcut: system fonts of macOS, the only CI platform so far; replace with a bundled font when Linux CI starts
const String LATIN = "/System/Library/Fonts/Supplemental/Arial.ttf";
const String JAPANESE = "/System/Library/Fonts/ヒラギノ角ゴシック W3.ttc";

fn void loads_and_scales_metrics()
{
	Font f;
	f.load(mem, LATIN)!!;
	defer f.free(mem);
	Metrics m = f.metrics(16);
	test::@check(m.ascender > 10 && m.ascender < 16, "ascender %f", m.ascender);
	test::@check(m.descender < 0);
	test::eq(f.metrics(32).ascender, m.ascender * 2);
}

fn void kerning_makes_av_narrower_than_its_letters()
{
	Font f;
	f.load(mem, LATIN)!!;
	defer f.free(mem);
	test::@check(f.width("AV", 100) < f.width("A", 100) + f.width("V", 100));
}

fn void japanese_shapes_without_missing_glyphs()
{
	Font f;
	f.load(mem, JAPANESE)!!;
	defer f.free(mem);
	@pool()
	{
		Glyph[] g = f.shape("日本語のテキスト", 16, tmem);
		test::@check(g.len == 8);
		foreach (x : g) test::@check(x.id != 0);
		test::@check(g[1].cluster == 3); // UTF-8: three bytes per character
	};
}

fn void a_file_that_is_not_a_font_fails()
{
	Font f;
	test::eq(@catch(f.load(mem, "test/font_test.c3")), text::FONT_INVALID);
}
