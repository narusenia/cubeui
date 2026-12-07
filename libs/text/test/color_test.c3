module text::color_test @test;
import text, std::io::file, std::os::env;

// The system's emoji font: sbix PNG images on macOS, COLR layers on Windows, CBDT PNG images on Linux when installed.
const String EMOJI = env::DARWIN ??? "/System/Library/Fonts/Apple Color Emoji.ttc"
	: env::WIN32 ??? "C:/Windows/Fonts/seguiemj.ttf"
	: "/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf";

fn void emoji_rasterize_in_color_on_every_engine() {
	if (!file::is_file(EMOJI)) return; // no emoji font on this machine
	foreach (engine : (Engine[]) { HARFBUZZ, text::DEFAULT_ENGINE }) {
		Font f;
		f.load(mem, EMOJI, engine: engine)!!;
		defer f.free();
		test::@check(f.color, "%s: the emoji font has color glyphs", engine);

		@pool() {
			Glyph[] glyphs = f.shape("😀", 32, tmem);
			test::@check(glyphs.len == 1 && glyphs[0].id != 0, "%s: one glyph for the face", engine);
			Bitmap b = f.rasterize_color(glyphs[0].id, 32, tmem);
			test::@check(
				b.color && b.width >= 24 && b.width <= 48 && b.height >= 24 && b.height <= 48,
				"%s: %dx%d",
				engine,
				b.width,
				b.height
			);
			bool tinted = false;
			for (sz i = 0; i < b.pixels.len; i += 4) {
				if (b.pixels[i + 3] > 200 && b.pixels[i] > b.pixels[i + 2] + 80) tinted = true; // the yellow face
			}
			test::@check(tinted, "%s: the face is yellow, not gray", engine);
		};
	}
}

fn void outline_fonts_have_no_color() {
	Font f;
	f.load(mem, "../../test/fonts/NotoSansJP.ttf")!!;
	defer f.free();
	test::@check(!f.color);
	@pool() {
		test::@check(!f.rasterize_color(f.shape("a", 16, tmem)[0].id, 16, tmem).pixels.len);
	};
}
