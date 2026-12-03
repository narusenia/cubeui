// Fonts and shaping on HarfBuzz. Sizes are in pixels; HarfBuzz works in font units, converted here.
module text;
import text::hb, std::io;

excuse FONT_INVALID;

struct Font
{
	char[] data;   // the font file; HarfBuzz reads it in place
	void* blob;
	void* face;
	void* font;
	float units_per_em;
}

struct Metrics { float ascender, descender, line_gap; } // descender is negative, as in the font

struct Glyph
{
	uint id;       // glyph index in the font; 0 is the missing glyph
	uint cluster;  // byte offset of the text it came from
	float advance, x_offset, y_offset;
}

<* Load face `index` of the font file at `path`. *>
fn Font*? Font.load(&self, Allocator allocator, String path, uint index = 0)
{
	self.data = file::load(allocator, path)!;
	self.blob = hb::blob_create(self.data.ptr, (uint)self.data.len, hb::MEMORY_MODE_READONLY, null, null);
	self.face = hb::face_create(self.blob, index);
	if (hb::face_get_glyph_count(self.face) == 0)
	{
		self.free(allocator);
		return FONT_INVALID~;
	}
	self.font = hb::font_create(self.face);
	self.units_per_em = hb::face_get_upem(self.face);
	return self;
}

fn void Font.free(&self, Allocator allocator)
{
	if (self.font) hb::font_destroy(self.font);
	if (self.face) hb::face_destroy(self.face);
	if (self.blob) hb::blob_destroy(self.blob);
	alloc::free(allocator, self.data.ptr);
	*self = {};
}

fn Metrics Font.metrics(&self, float size)
{
	FontExtents e;
	hb::font_get_h_extents(self.font, &e);
	float k = size / self.units_per_em;
	return { e.ascender * k, e.descender * k, e.line_gap * k };
}

<* Shape `s` at `size` pixels into glyphs, in visual order. *>
fn Glyph[] Font.shape(&self, String s, float size, Allocator allocator)
{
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
	for (uint i = 0; i < count; i++)
	{
		glyphs[i] = { infos[i].codepoint, infos[i].cluster, positions[i].x_advance * k, positions[i].x_offset * k, positions[i].y_offset * k };
	}
	return glyphs;
}

<* Width of `s` set on one line at `size` pixels. *>
fn float Font.width(&self, String s, float size)
{
	float w = 0;
	@pool()
	{
		foreach (g : self.shape(s, size, tmem)) w += g.advance;
	};
	return w;
}
