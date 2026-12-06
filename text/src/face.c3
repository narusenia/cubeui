// The text interface: what a font library does for one face. Font, the fallback chain, wrapping and the atlas are
// built on it.
module text;
import std::collections::list;

<* Which library opens, shapes and outlines fonts. *>
enum Engine {
	HARFBUZZ, // everywhere; the reference for tests
	CORETEXT, // macOS
	FREETYPE, // Linux: HarfBuzz shapes, FreeType rasterizes with hinting
	DIRECTWRITE, // Windows: HarfBuzz shapes, DirectWrite rasterizes
}

<* The engine fonts load with unless told: the platform's own where qbui has one. *>
const Engine DEFAULT_ENGINE = env::DARWIN ??? CORETEXT
	: env::LINUX ??? FREETYPE
	: env::WIN32 ??? DIRECTWRITE
	: HARFBUZZ;

<* An OpenType feature for the whole text: its four-letter tag as a number and its value, 0 for off, 1 for on. *>
struct FontFeature {
	uint tag;
	uint value;
}

<* Features a font chain keeps; more are ignored. *>
const int FONT_FEATURES = 8;

<*
 The feature `tag` set to `value`: `text::feature("liga", 0)` turns standard ligatures off, `text::feature("tnum", 1)`
 makes digits one width.
 @require tag.len == 4 : "an OpenType tag has four letters"
*>
fn FontFeature feature(String tag, uint value = 1) {
	return { (uint)tag[0] << 24 | (uint)tag[1] << 16 | (uint)tag[2] << 8 | (uint)tag[3], value };
}

<* One shaped glyph in font units. *>
struct Shaped {
	uint id; // glyph index; 0 when the face lacks the character
	uint cluster; // byte offset in the shaped text
	float advance, x_offset, y_offset;
}

<* The ink box of a glyph in font units, y up: the top-left corner and the size, with `height` negative. *>
struct GlyphBox {
	float x_bearing, y_bearing, width, height;
}

<* How glyph outlines in font units land in a raster: x * k + dx, dy - y * k. *>
struct GlyphDraw {
	Raster raster;
	float k, dx, dy;
}

macro float GlyphDraw.x(&self, float x) => x * self.k + self.dx;

macro float GlyphDraw.y(&self, float y) => self.dy - y * self.k;

<*
 One font face opened by an engine. Lengths are in font units; `size`, in pixels, is what the text is set at, for
 engines that adjust a face to its size (optical sizes, tracking).
*>
interface Face {
	fn float units_per_em();
	fn uint glyph_count();
	<* Weight of a variable font, 100 to 900; faces without a weight axis ignore it. *>
	fn void set_weight(float weight);
	<* OpenType features for the text shaped from now on, replacing those set before; the face copies them. *>
	fn void set_features(FontFeature[] features);
	<* Ascender, descender (negative), line gap, and where the underline goes and how thick it is. *>
	fn Metrics metrics(float size);
	<* Append the glyphs of `s` in visual order; characters the face lacks get glyph 0. *>
	fn void shape(String s, float size, List{Shaped}* out);
	fn GlyphBox glyph_box(uint id, float size);
	<* Draw the outline of glyph `id` into `d`'s raster. *>
	fn void draw(uint id, float size, GlyphDraw* d);
	<* Rasterize glyph `id` at `size` pixels itself, for engines with their own rasterizer; see `Font.rasterize`. *>
	fn Bitmap render(uint id, float size, Allocator allocator) @optional;
	<* Whether the face has color glyphs, such as emoji. *>
	fn bool has_color() @optional;
	<* Glyph `id` at `size` pixels in color; an empty bitmap when it has no color form. *>
	fn Bitmap render_color(uint id, float size, Allocator allocator) @optional;
	<* Release the face and free it. *>
	fn void free();
}

<*
 Open face `index` of the font file at `path` with `engine` (HarfBuzz where the engine is not available), allocated
 from `allocator`. Fails when the file cannot be read or holds no glyphs in that face, after logging why.
*>
fn Face? open_face(Allocator allocator, String path, uint index, Engine engine) {
	$if env::DARWIN:
		if (engine == CORETEXT) return open_coretext(allocator, path, index);
	$endif
	$if env::LINUX:
		if (engine == FREETYPE) return open_freetype(allocator, path, index);
	$endif
	$if env::WIN32:
		if (engine == DIRECTWRITE) return open_directwrite(allocator, path, index);
	$endif
	return open_harfbuzz(allocator, path, index);
}
