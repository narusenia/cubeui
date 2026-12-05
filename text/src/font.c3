// Fonts and shaping on HarfBuzz. Sizes are in pixels; HarfBuzz works in font units, converted here.
module text;
import text::hb, text::logging, text::system, std::io, std::math, std::collections::list;

// c3fmt off: c3fmt 0.3.4 does not know `excuse` and indents it
<* The file has no glyphs, so it is not a font HarfBuzz can use. *>
excuse FONT_INVALID;
// c3fmt on

<*
 A font face with the HarfBuzz objects that shape and draw it, and the fonts tried after it for characters it
 lacks: the fallback chain the first font owns.
*>
struct Font {
	Allocator allocator;
	String path;
	uint index; // face in a collection file
	void* blob; // the file, mapped by HarfBuzz
	void* face;
	void* font;
	void* draw_funcs;
	float units_per_em;
	float weight; // of a variable font; the fallbacks follow the first font's
	ushort id; // place in the fallback chain, 0 for the first font; part of the atlas key
	Font* fallback; // the next font in the chain
	bool system_fallback; // on the first font: when the chain lacks a character, add an installed font that has it
}

<* Vertical metrics in pixels. The descender is negative, as in the font. *>
struct Metrics {
	float ascender, descender, line_gap;
}

<* One shaped glyph. Advance and offsets are in pixels. *>
struct Glyph {
	uint id; // glyph index in `font`; 0 is the missing glyph
	uint cluster; // byte offset of the text it came from
	float advance, x_offset, y_offset;
	Font* font; // the font of the chain that has the glyph
}

<* A font file installed on the system, and the PostScript name of the face in it. *>
struct SystemFont {
	String path;
	String postscript_name;
}

<*
 Load face `index` of the font file at `path`, with system fallback on. HarfBuzz maps the file; release it with
 `free`, which also frees the fallback chain. Memory the font keeps comes from `allocator`.
*>
fn Font*? Font.load(&self, Allocator allocator, String path, uint index = 0) {
	*self = { .allocator = allocator, .index = index, .system_fallback = true };
	@pool() {
		self.blob = hb::blob_create_from_file_or_fail(path.zstr_tcopy());
	};
	if (!self.blob) {
		logging::error("cannot read font %s", path);
		return file::is_file(path) ? io::UNKNOWN_ERROR~ : io::FILE_NOT_FOUND~;
	}
	self.path = path.copy(allocator);

	self.face = hb::face_create(self.blob, index);
	if (hb::face_get_glyph_count(self.face) == 0) {
		logging::error("%s has no glyphs in face %d", path, index);
		self.free();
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

<*
 Load the installed font named `name` (see `system::find`), with system fallback on. NOT_FOUND when no installed
 font has that name, which is always so where cubeui cannot look fonts up yet.
*>
fn Font*? Font.load_system(&self, Allocator allocator, String name) => @pool() {
	SystemFont found = system::find(tmem, name)!;
	return self.load(allocator, found.path, face_index(found)!);
}

<* Load the font the system shows its own interface in, with system fallback on; NOT_FOUND as in `load_system`. *>
fn Font*? Font.load_system_ui(&self, Allocator allocator) => @pool() {
	SystemFont found = system::ui(tmem)!;
	return self.load(allocator, found.path, face_index(found)!);
}

<* Load the font file at `path` as the last fallback of this chain; this font frees it. *>
fn Font*? Font.add_fallback(&self, String path, uint index = 0) {
	Font* f = alloc::new(self.allocator, Font);
	if (catch err = f.load(self.allocator, path, index)) {
		alloc::free(self.allocator, f);
		return err~;
	}
	append(self, f);
	return f;
}

<* Load the installed font named `name` as the last fallback of this chain; NOT_FOUND as in `load_system`. *>
fn Font*? Font.add_system_fallback(&self, String name) => @pool() {
	SystemFont found = system::find(tmem, name)!;
	return self.add_fallback(found.path, face_index(found)!);
}

fn void append(Font* self, Font* f) @private {
	Font* last = self;
	while (last.fallback) last = last.fallback;
	f.id = last.id + 1;
	f.system_fallback = false;
	f.set_weight(self.weight);
	last.fallback = f;
}

// The face of a collection file that has the PostScript name; NOT_FOUND when none has.
fn uint? face_index(SystemFont found) @private {
	void* blob;
	@pool() {
		blob = hb::blob_create_from_file_or_fail(found.path.zstr_tcopy());
	};
	if (!blob) return NOT_FOUND~;
	defer hb::blob_destroy(blob);
	for (uint i = 0; i < hb::face_count(blob); i++) {
		void* face = hb::face_create(blob, i);
		defer hb::face_destroy(face);
		char[256] name;
		uint size = name.len;
		hb::ot_name_get_utf8(face, hb::NAME_ID_POSTSCRIPT, null, &size, &name);
		if (name[:size] == found.postscript_name) return i;
	}
	return NOT_FOUND~;
}

<*
 Weight of a variable font, 100 (thin) to 900 (black), for this font and the fallbacks after it, including those
 added later. Fonts without a weight axis ignore it. Loading sets 400.
*>
fn void Font.set_weight(&self, float weight) {
	for (Font* f = self; f; f = f.fallback) {
		f.weight = weight;
		Variation v = { hb::TAG_WGHT, weight };
		hb::font_set_variations(f.font, &v, 1);
	}
}

<* Destroy the HarfBuzz objects and free the fallback chain. *>
fn void Font.free(&self) {
	if (self.fallback) {
		Font* next = self.fallback;
		next.free();
		alloc::free(self.allocator, next);
	}
	if (self.draw_funcs) hb::draw_funcs_destroy(self.draw_funcs);
	if (self.font) hb::font_destroy(self.font);
	if (self.face) hb::face_destroy(self.face);
	if (self.blob) hb::blob_destroy(self.blob);
	if (self.path.len) self.path.free(self.allocator);
	*self = { };
}

<* Vertical metrics at `size` pixels. *>
fn Metrics Font.metrics(&self, float size) {
	FontExtents e;
	hb::font_get_h_extents(self.font, &e);
	float k = size / self.units_per_em;
	return { e.ascender * k, e.descender * k, e.line_gap * k };
}

<*
 Shape `s` at `size` pixels into glyphs, in visual order. Characters this font lacks are shaped with the next font
 of the chain that has them; each glyph names its font. The array is allocated from `allocator`.
*>
fn Glyph[] Font.shape(&self, String s, float size, Allocator allocator) {
	List{Glyph} glyphs;
	glyphs.init(allocator);
	shape_into(self, &glyphs, s, 0, size, self);
	return glyphs.array_view();
}

fn void shape_into(Font* self, List{Glyph}* out, String s, uint base, float size, Font* first) @private {
	void* buffer = hb::buffer_create();
	defer hb::buffer_destroy(buffer);
	hb::buffer_add_utf8(buffer, s.ptr, (CInt)s.len, 0, (CInt)s.len);
	hb::buffer_guess_segment_properties(buffer);
	hb::shape(self.font, buffer, null, 0);

	uint count;
	GlyphInfo* infos = hb::buffer_get_glyph_infos(buffer, &count);
	GlyphPosition* positions = hb::buffer_get_glyph_positions(buffer, &count);
	float k = size / self.units_per_em;
	for (uint i = 0; i < count;) {
		uint run = i;
		while (run < count && infos[run].codepoint == 0) run++;
		if (run > i) {
			// bytes of the missing run: from its lowest cluster to the next cluster after its highest, either direction
			uint start = uint::max;
			uint high = 0;
			for (uint j = i; j < run; j++) {
				start = min(start, infos[j].cluster);
				high = max(high, infos[j].cluster);
			}
			uint end = (uint)s.len;
			for (uint j = 0; j < count; j++) if (infos[j].cluster > high) end = min(end, infos[j].cluster);
			Font* next = self.fallback ?: find_installed(first, s[start:end - start]);
			if (next) {
				shape_into(next, out, s[start:end - start], base + start, size, first);
				i = run;
				continue;
			}
			run = i + 1; // no font has it: keep the missing glyph
		}
		out.push(
			{
				infos[i].codepoint,
				base + infos[i].cluster,
				positions[i].x_advance * k,
				positions[i].x_offset * k,
				positions[i].y_offset * k,
				self
			}
		);
		i++;
	}
}

// With system fallback on: an installed font for `chars`, added to the chain; null when there is none or it is
// already in the chain, so it lacks them too.
fn Font* find_installed(Font* self, String chars) @private {
	if (!self.system_fallback) return null;
	@pool() {
		SystemFont? found = system::for_text(tmem, chars);
		if (catch found) return null;
		uint? index = face_index(found);
		if (catch index) return null;
		for (Font* f = self; f; f = f.fallback) if (f.path == found.path && f.index == index) return null;
		return self.add_fallback(found.path, index) ?? null;
	};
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
