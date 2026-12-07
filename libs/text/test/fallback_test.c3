module text::fallback_test @test;
import text;

const String NOTO = "../../test/fonts/NotoSansJP.ttf";

fn void an_unknown_system_font_name_is_not_found() {
	Font f;
	test::eq(@catch(f.load_system(mem, "No Such Font Anywhere")), NOT_FOUND);
}

fn void a_system_font_name_that_is_not_utf8_is_not_found() {
	Font f;
	test::eq(@catch(f.load_system(mem, "\xff")), NOT_FOUND);
}

module text::fallback_test_darwin @test @feat(DARWIN);
import text;

// Helvetica ships with macOS and has no Japanese; Noto Sans JP is downloaded by `mise run fonts`.
const String NOTO = "../../test/fonts/NotoSansJP.ttf";

fn void a_system_font_loads_by_family_name() {
	Font f;
	f.load_system(mem, "helvetica")!!;
	defer f.free();

	test::@check(f.path.ends_with("Helvetica.ttc"), "path %s", f.path);
	test::@check(f.width("a", 16) > 0);
}

fn void the_system_interface_font_loads() {
	Font f;
	f.load_system_ui(mem)!!;
	defer f.free();

	test::@check(f.width("a", 16) > 0, "path %s", f.path);
	@pool() {
		test::@check(f.shape("a", 16, tmem)[0].id != 0, "path %s", f.path);
	};
}

fn void the_system_interface_font_is_regular_at_400() {
	// SFNS.ttf's own instance is almost the thinnest weight; 400 must still be heavier than 200
	Font f;
	f.load_system_ui(mem)!!;
	defer f.free();
	long[2] ink;
	foreach (i, float weight : { 400f, 200f }) {
		f.set_weight(weight);
		@pool() {
			foreach (c : f.rasterize(f.shape("l", 32, tmem)[0].id, 32, tmem).pixels) ink[i] += c;
		};
	}
	test::@check(ink[0] > ink[1], "ink at 400 %d, at 200 %d", ink[0], ink[1]);
}

fn void the_system_interface_font_is_normal_width() {
	// SFNS.ttf's own instance on macOS 15 is also the narrowest width; an m of normal width is wider than 0.7em
	Font f;
	f.load_system_ui(mem)!!;
	defer f.free();
	f.set_weight(400);
	test::@check(f.width("m", 100) > 70, "m is %f wide at 100px", f.width("m", 100));
}

fn void without_fallback_a_missing_character_keeps_the_missing_glyph() {
	Font f;
	f.load_system(mem, "Helvetica")!!;
	defer f.free();
	f.system_fallback = false;

	@pool() {
		Glyph[] g = f.shape("aあb", 16, tmem);
		test::@check(g.len == 3, "%s", g.len);
		test::@check(g[1].id == 0, "%s", g[1].id);
		test::@check(g[1].font == &f);
	};
}

fn void a_missing_character_comes_from_the_fallback_font() {
	Font f;
	f.load_system(mem, "Helvetica")!!;
	defer f.free();
	f.system_fallback = false;
	Font* noto = f.add_fallback(NOTO)!!;

	@pool() {
		Glyph[] g = f.shape("aあb", 16, tmem);
		test::@check(g.len == 3, "%s", g.len);
		test::@check(g[0].font == &f && g[2].font == &f);
		test::@check(g[1].font == noto && g[1].id != 0);
		test::@check(g[1].cluster == 1, "%s", g[1].cluster);
		test::@check(g[2].cluster == 4, "%s", g[2].cluster);
		test::@check(g[1].advance == 16, "%s", g[1].advance); // Noto's full-width em, scaled by Noto's own units
	};
}

fn void system_fallback_adds_an_installed_font_once() {
	Font f;
	f.load_system(mem, "Helvetica")!!;
	defer f.free();

	@pool() {
		Glyph[] g = f.shape("aあ", 16, tmem);
		test::@check(g[1].id != 0 && g[1].font == f.fallback);
		test::@check(f.fallback.id == 1, "%s", f.fallback.id);
		f.shape("いう", 16, tmem);
		test::@check(f.fallback.fallback == null, "the same installed font is added again");
	};
}

fn void each_font_of_the_chain_has_its_own_atlas_glyphs() {
	Font f;
	f.load_system(mem, "Helvetica")!!;
	defer f.free();
	Font* noto = f.add_fallback(NOTO)!!;
	Atlas atlas;
	atlas.init(mem);
	defer atlas.free();

	(void)atlas.get(&f, 36, 16);
	(void)atlas.get(noto, 36, 16);
	test::@check(atlas.rasterized == 2, "%s", atlas.rasterized);
}

fn void fallbacks_follow_the_weight_of_the_first_font() {
	Font f;
	f.load_system(mem, "Helvetica")!!;
	defer f.free();
	f.system_fallback = false;
	Font* before = f.add_fallback(NOTO)!!;
	f.set_weight(900);
	Font* after = f.add_fallback(NOTO)!!;

	test::@check(before.weight == 900 && after.weight == 900, "%s %s", before.weight, after.weight);
	@pool() {
		Bitmap heavy = before.rasterize(before.shape("あ", 32, tmem)[0].id, 32, tmem);
		after.set_weight(100);
		Bitmap thin = after.rasterize(after.shape("あ", 32, tmem)[0].id, 32, tmem);
		int ink_heavy;
		int ink_thin;
		foreach (p : heavy.pixels) ink_heavy += p;
		foreach (p : thin.pixels) ink_thin += p;
		test::@check(ink_heavy > ink_thin, "%d %d", ink_heavy, ink_thin);
	};
}

fn void turning_system_fallback_on_shapes_cached_text_again() {
	Font f;
	f.load(mem, NOTO)!!;
	defer f.free();

	@pool() {
		f.set_system_fallback(false);
		test::eq(f.shape("ש", 16, tmem)[0].id, (uint)0);
		f.set_system_fallback(true);
		test::@check(f.shape("ש", 16, tmem)[0].id != 0, "a system font has Hebrew");
	};
}

// Text from fallback fonts between right-to-left runs shows each character once.
fn void fallbacks_inside_reordered_runs_add_no_glyphs_twice() {
	Font f;
	f.load_system(mem, "Helvetica", engine: HARFBUZZ)!!;
	defer f.free();

	foreach (String s : (String[]) { "a漢字א ٠", "aא ٠ב c" }) {
		@pool() {
			Glyph[] glyphs = f.shape(s, 16, tmem);
			foreach (i, g : glyphs) {
				for (sz j = i + 1; j < glyphs.len; j++) {
					test::@check(
						glyphs[j].cluster != g.cluster || glyphs[j].font == g.font,
						"%s: byte %d twice",
						s,
						g.cluster
					);
				}
			}
		};
	}
}

module text::fallback_test_linux @test @feat(LINUX);
import text;

// DejaVu ships with Ubuntu (and its CI runners); it has Latin and Hebrew, no Japanese.
const String NOTO = "../../test/fonts/NotoSansJP.ttf";

fn void a_system_font_loads_by_family_name() {
	Font f;
	f.load_system(mem, "dejavu sans")!!;
	defer f.free();

	test::@check(f.path.ends_with("DejaVuSans.ttf"), "path %s", f.path);
	test::@check(f.width("a", 16) > 0);
}

fn void a_system_font_loads_by_postscript_name() {
	Font f;
	f.load_system(mem, "DejaVuSans-Bold")!!;
	defer f.free();

	test::@check(f.path.ends_with("DejaVuSans-Bold.ttf"), "path %s", f.path);
}

fn void the_system_interface_font_loads() {
	Font f;
	f.load_system_ui(mem)!!;
	defer f.free();

	@pool() {
		test::@check(f.shape("a", 16, tmem)[0].id != 0, "path %s", f.path);
	};
}

fn void a_missing_character_comes_from_an_installed_font() {
	Font f;
	f.load(mem, NOTO)!!;
	defer f.free();

	@pool() {
		test::@check(f.shape("ש", 16, tmem)[0].id != 0, "an installed font has Hebrew");
	};
}

module text::fallback_test_windows @test @feat(WIN32);
import text;

// Arial and Segoe UI ship with Windows (and its CI runners); Noto Sans JP has no Hebrew.
const String NOTO = "../../test/fonts/NotoSansJP.ttf";

fn void a_system_font_loads_by_family_name() {
	Font f;
	f.load_system(mem, "arial")!!;
	defer f.free();

	test::@check(f.path.to_lower_tcopy().ends_with("arial.ttf"), "path %s", f.path);
	test::@check(f.width("a", 16) > 0);
}

fn void the_system_interface_font_loads() {
	Font f;
	f.load_system_ui(mem)!!;
	defer f.free();

	@pool() {
		test::@check(f.shape("a", 16, tmem)[0].id != 0, "path %s", f.path);
	};
}

fn void a_missing_character_comes_from_an_installed_font() {
	Font f;
	f.load(mem, NOTO)!!;
	defer f.free();

	@pool() {
		test::@check(f.shape("ש", 16, tmem)[0].id != 0, "an installed font has Hebrew");
	};
}
