module text::atlas_test @test;
import text;

const String NOTO = "../assets/fonts/NotoSansJP.ttf";

fn void a_glyph_is_rasterized_once_and_reused() {
	Font f;
	f.load(mem, NOTO)!!;
	defer f.free(mem);
	Atlas a;
	a.init(mem);
	defer a.free();

	@pool() {
		uint id = f.shape("あ", 16, tmem)[0].id;
		AtlasGlyph first = a.get(&f, id, 16)!!;
		AtlasGlyph again = a.get(&f, id, 16)!!;
		test::@check(a.rasterized == 1, "%s", a.rasterized);
		test::@check(first.x == again.x && first.y == again.y && first.width == again.width);

		a.get(&f, id, 24)!!;
		test::@check(a.rasterized == 2, "%s", a.rasterized); // another size is another bitmap
	};
}

fn void glyphs_do_not_overlap_and_have_ink() {
	Font f;
	f.load(mem, NOTO)!!;
	defer f.free(mem);
	Atlas a;
	a.init(mem);
	defer a.free();

	@pool() {
		Glyph[] g = f.shape("Ig", 32, tmem);
		AtlasGlyph i = a.get(&f, g[0].id, 32)!!;
		AtlasGlyph j = a.get(&f, g[1].id, 32)!!;
		test::@check(j.x >= i.x + i.width);
		test::@check(i.top > 20 && j.top - (int)j.height < 0, "g descends below the baseline");

		// the stem of I is solid in its middle row, and the padding ring is empty
		uint mid = i.y + i.height / 2;
		bool solid;
		for (uint x = i.x; x < i.x + i.width; x++) solid = solid || a.pixels[(sz)mid * a.width + x] == 255;
		test::@check(solid);
		test::@check(a.pixels[(sz)i.y * a.width + i.x] == 0);
	};
}

fn void spaces_take_no_room() {
	Font f;
	f.load(mem, NOTO)!!;
	defer f.free(mem);
	Atlas a;
	a.init(mem);
	defer a.free();

	@pool() {
		AtlasGlyph s = a.get(&f, f.shape(" ", 16, tmem)[0].id, 16)!!;
		test::@check(s.width == 0, "%s", s.width);
		test::@check(a.shelf_x == 0, "%s", a.shelf_x);
	};
}

fn void a_full_atlas_fails() {
	Font f;
	f.load(mem, NOTO)!!;
	defer f.free(mem);
	Atlas a;
	a.init(mem, 16, 16, 32);
	defer a.free();

	@pool() {
		test::eq(@catch(a.get(&f, f.shape("あ", 64, tmem)[0].id, 64)), text::ATLAS_FULL);
	};
}

fn void a_full_atlas_grows_and_keeps_its_glyphs() {
	Font f;
	f.load(mem, NOTO)!!;
	defer f.free(mem);
	Atlas a;
	a.init(mem, 64, 64, 1024);
	defer a.free();

	@pool() {
		Glyph[] glyphs = f.shape("あいうえおかきくけこさしすせそ", 24, tmem);
		AtlasGlyph first = a.get(&f, glyphs[0].id, 24)!!;
		sz row_start = (sz)(first.y + first.height / 2) * a.width + first.x;
		char[] first_row = mem::temp_array(char, first.width);
		first_row[..] = a.pixels[row_start:first.width];
		foreach (g : glyphs) a.get(&f, g.id, 24)!!;

		test::@check(a.height > 64 && a.height <= 1024, "%s", a.height);
		test::eq(a.pixels.len, (sz)a.width * a.height);
		AtlasGlyph again = a.get(&f, glyphs[0].id, 24)!!;
		test::@check(again.x == first.x && again.y == first.y);
		test::eq(a.pixels[row_start:first.width], first_row);
	};
}
