// Fonts and shaping on HarfBuzz. Sizes are in pixels; HarfBuzz works in font units, converted here.
module text;
import text::hb, text::logging, std::io, std::math;

// c3fmt off: c3fmt 0.3.4 does not know `excuse` and indents it
<* The file has no glyphs, so it is not a font HarfBuzz can use. *>
excuse FONT_INVALID;
// c3fmt on

<* A font face with the HarfBuzz objects that shape and draw it. *>
struct Font {
	char[] data; // the font file; HarfBuzz reads it in place
	void* blob;
	void* face;
	void* font;
	void* draw_funcs;
	float units_per_em;
}

<* Vertical metrics in pixels. The descender is negative, as in the font. *>
struct Metrics {
	float ascender, descender, line_gap;
}

<* One shaped glyph. Advance and offsets are in pixels. *>
struct Glyph {
	uint id; // glyph index in the font; 0 is the missing glyph
	uint cluster; // byte offset of the text it came from
	float advance, x_offset, y_offset;
}

<*
 Load face `index` of the font file at `path`. The file is read into memory from `allocator`; release it with
 `free` and the same allocator.
*>
fn Font*? Font.load(&self, Allocator allocator, String path, uint index = 0) {
	char[]? data = file::load(allocator, path);
	if (catch err = data) {
		logging::error("cannot read font %s: %s", path, err);
		return err~;
	}
	self.data = data;

	self.blob = hb::blob_create(self.data.ptr, (uint)self.data.len, hb::MEMORY_MODE_READONLY, null, null);
	self.face = hb::face_create(self.blob, index);
	if (hb::face_get_glyph_count(self.face) == 0) {
		logging::error("%s has no glyphs in face %d", path, index);
		self.free(allocator);
		return FONT_INVALID~;
	}

	self.font = hb::font_create(self.face);
	self.draw_funcs = new_draw_funcs();
	self.set_weight(400);
	self.units_per_em = hb::face_get_upem(self.face);
	logging::info(
		"loaded %s: %d glyphs, %d units per em",
		path,
		hb::face_get_glyph_count(self.face),
		self.units_per_em
	);
	return self;
}

<* Weight of a variable font, 100 (thin) to 900 (black). Fonts without a weight axis ignore it. Loading sets 400. *>
fn void Font.set_weight(&self, float weight) {
	Variation v = { hb::TAG_WGHT, weight };
	hb::font_set_variations(self.font, &v, 1);
}

<* Destroy the HarfBuzz objects and release the file data, with the allocator given to `load`. *>
fn void Font.free(&self, Allocator allocator) {
	if (self.draw_funcs) hb::draw_funcs_destroy(self.draw_funcs);
	if (self.font) hb::font_destroy(self.font);
	if (self.face) hb::face_destroy(self.face);
	if (self.blob) hb::blob_destroy(self.blob);
	alloc::free(allocator, self.data.ptr);
	*self = { };
}

<* Vertical metrics at `size` pixels. *>
fn Metrics Font.metrics(&self, float size) {
	FontExtents e;
	hb::font_get_h_extents(self.font, &e);
	float k = size / self.units_per_em;
	return { e.ascender * k, e.descender * k, e.line_gap * k };
}

<* Shape `s` at `size` pixels into glyphs, in visual order. The array is allocated from `allocator`. *>
fn Glyph[] Font.shape(&self, String s, float size, Allocator allocator) {
	void* buffer = hb::buffer_create();
	defer hb::buffer_destroy(buffer);

	hb::buffer_add_utf8(buffer, s.ptr, (CInt)s.len, 0, (CInt)s.len);
	hb::buffer_guess_segment_properties(buffer);
	hb::shape(self.font, buffer, null, 0);

	uint count;
	GlyphInfo* infos = hb::buffer_get_glyph_infos(buffer, &count);
	GlyphPosition* positions = hb::buffer_get_glyph_positions(buffer, &count);
	float k = size / self.units_per_em;
	Glyph[] glyphs = alloc::new_array(allocator, Glyph, count);
	for (uint i = 0; i < count; i++) {
		glyphs[i] = {
			infos[i].codepoint,
			infos[i].cluster,
			positions[i].x_advance * k,
			positions[i].x_offset * k,
			positions[i].y_offset * k
		};
	}
	return glyphs;
}

<* Width of `s` set on one line at `size` pixels. *>
fn float Font.width(&self, String s, float size) {
	float w = 0;
	@pool() {
		foreach (g : self.shape(s, size, tmem)) w += g.advance;
	};
	return w;
}

<* Coverage of one glyph, 8 bits per pixel. Placed at (pen_x + left, baseline_y - top). *>
struct Bitmap {
	char[] pixels;
	uint width, height;
	int left, top;
}

<*
 Rasterize glyph `id` at `size` pixels into pixels allocated from `allocator`. Glyphs without an outline, such as
 spaces, give an empty bitmap with no pixels.
*>
fn Bitmap Font.rasterize(&self, uint id, float size, Allocator allocator) {
	GlyphExtents e;
	hb::font_get_glyph_extents(self.font, id, &e);
	if (e.width == 0 || e.height == 0) return { };

	float k = size / self.units_per_em;
	// one pixel of padding on each side keeps antialiased edges and the rasterizer's spill inside
	int x0 = (int)math::floor(e.x_bearing * k) - 1;
	int x1 = (int)math::ceil((float)(e.x_bearing + e.width) * k) + 1;
	int top = (int)math::ceil(e.y_bearing * k) + 1;
	int bottom = (int)math::floor((float)(e.y_bearing + e.height) * k) - 1;
	Bitmap b = { .width = (uint)(x1 - x0), .height = (uint)(top - bottom), .left = x0, .top = top };
	b.pixels = alloc::new_array(allocator, char, (sz)b.width * b.height);

	@pool() {
		GlyphDraw d = { .k = k, .dx = (float)-x0, .dy = (float)top };
		d.raster.init(tmem, b.width, b.height);
		hb::font_draw_glyph(self.font, id, self.draw_funcs, &d);
		d.raster.fill(b.pixels);
	};
	return b;
}

<* Release the pixels, with the allocator given to `Font.rasterize`. *>
fn void Bitmap.free(&self, Allocator allocator) => alloc::free(allocator, self.pixels.ptr);

struct GlyphDraw @private {
	Raster raster;
	float k, dx, dy; // font units to bitmap pixels: x * k + dx, dy - y * k
}

macro float GlyphDraw.x(&self, float x) => x * self.k + self.dx;
macro float GlyphDraw.y(&self, float y) => self.dy - y * self.k;

fn void* new_draw_funcs() @private {
	void* f = hb::draw_funcs_create();
	hb::draw_funcs_set_move_to_func(f, &draw_move_to, null, null);
	hb::draw_funcs_set_line_to_func(f, &draw_line_to, null, null);
	hb::draw_funcs_set_quadratic_to_func(f, &draw_quadratic_to, null, null);
	hb::draw_funcs_set_cubic_to_func(f, &draw_cubic_to, null, null);
	hb::draw_funcs_set_close_path_func(f, &draw_close_path, null, null);
	hb::draw_funcs_make_immutable(f);
	return f;
}

fn void draw_move_to(void* f, void* data, DrawState* st, float x, float y, void* user) @private {
	GlyphDraw* d = data;
	d.raster.move_to(d.x(x), d.y(y));
}

fn void draw_line_to(void* f, void* data, DrawState* st, float x, float y, void* user) @private {
	GlyphDraw* d = data;
	d.raster.line_to(d.x(x), d.y(y));
}

fn void draw_quadratic_to(
	void* f,
	void* data,
	DrawState* st,
	float cx,
	float cy,
	float x,
	float y,
	void* user
) @private {
	GlyphDraw* d = data;
	d.raster.quadratic_to(d.x(cx), d.y(cy), d.x(x), d.y(y));
}

fn void draw_cubic_to(
	void* f,
	void* data,
	DrawState* st,
	float c1x,
	float c1y,
	float c2x,
	float c2y,
	float x,
	float y,
	void* user
) @private {
	GlyphDraw* d = data;
	d.raster.cubic_to(d.x(c1x), d.y(c1y), d.x(c2x), d.y(c2y), d.x(x), d.y(y));
}

fn void draw_close_path(void* f, void* data, DrawState* st, void* user) @private {
	GlyphDraw* d = data;
	d.raster.close();
}
