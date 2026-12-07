// The text interface on FreeType: glyph bitmaps on Linux, hinted as fontconfig asks. HarfBuzz still opens, shapes and
// measures the face, so shaping and metrics match the HarfBuzz engine. libfreetype is opened at run time; without it
// faces fall back to HarfBuzz. Mirrors freetype/freetype.h where it is used.
module text @feat(LINUX);
import text::hb, text::logging, text::system, std::os, std::collections::list;

const int LOAD_NO_HINTING @private = 0x2;
const int LOAD_RENDER @private = 0x4;
const int LOAD_NO_BITMAP @private = 0x8; // embedded bitmaps may be 1-bit; the atlas takes 8-bit coverage
const int LOAD_FORCE_AUTOHINT @private = 0x20;
const int LOAD_TARGET_LIGHT @private = 1 << 16; // FT_LOAD_TARGET_(FT_RENDER_MODE_LIGHT)
const char PIXEL_MODE_GRAY @private = 2;

struct FtGeneric @private {
	void* data;
	void* finalizer;
}

// The leading fields of FT_FaceRec, up to the glyph slot.
struct FtFaceRec @private {
	CLong num_faces, face_index, face_flags, style_flags, num_glyphs;
	char* family_name;
	char* style_name;
	CInt num_fixed_sizes;
	void* available_sizes;
	CInt num_charmaps;
	void* charmaps;
	FtGeneric generic;
	CLong[4] bbox;
	ushort units_per_em;
	short ascender, descender, height, max_advance_width, max_advance_height, underline_position, underline_thickness;
	FtGlyphSlot* glyph;
}

struct FtBitmap @private {
	uint rows, width;
	CInt pitch;
	char* buffer;
	ushort num_grays;
	char pixel_mode, palette_mode;
	void* palette;
}

// The leading fields of FT_GlyphSlotRec, up to the bitmap's place.
struct FtGlyphSlot @private {
	void* library;
	void* face;
	void* next;
	uint glyph_index;
	FtGeneric generic;
	CLong[8] metrics;
	CLong linear_hori_advance, linear_vert_advance;
	CLong[2] advance;
	uint format;
	FtBitmap bitmap;
	CInt bitmap_left, bitmap_top;
}

alias PfnInitFreeType @private = fn CInt(void**);
alias PfnNewFace @private = fn CInt(void*, ZString, CLong, FtFaceRec**);
alias PfnDoneFace @private = fn CInt(FtFaceRec*);
alias PfnSetCharSize @private = fn CInt(FtFaceRec*, CLong, CLong, uint, uint);
alias PfnLoadGlyph @private = fn CInt(FtFaceRec*, uint, int);
alias PfnSetVarBlendCoordinates @private = fn CInt(FtFaceRec*, uint, CLong*);

struct FreeType @private {
	bool tried;
	void* library; // null when libfreetype is missing
	PfnNewFace new_face;
	PfnDoneFace done_face;
	PfnSetCharSize set_char_size;
	PfnLoadGlyph load_glyph;
	PfnSetVarBlendCoordinates set_var_blend_coordinates;
}

// shortcut: loaded on first use without a lock, fine while fonts load and glyphs rasterize on the main thread
FreeType ft @private;

<* A face shaped by HarfBuzz and rasterized by FreeType. *>
struct FtFace (Face) {
	Allocator allocator;
	Face hb; // an HbFace
	FtFaceRec* face;
	int load_flags;
}

<*
 Open face `index` of the file at `path` with FreeType, or with HarfBuzz alone without libfreetype; see `open_face`.
*>
fn Face? open_freetype(Allocator allocator, String path, uint index) {
	Face hb = open_harfbuzz(allocator, path, index)!;
	if (!load()) return hb;
	FtFaceRec* face;
	CInt err;
	@pool() {
		err = ft.new_face(ft.library, path.zstr_tcopy(), index, &face);
	};
	if (err) {
		logging::warn("FreeType cannot open %s (error %d); its glyphs are drawn without hinting", path, err);
		return hb;
	}
	FtFace* self = alloc::new(allocator, FtFace);
	*self = { allocator, hb, face, load_flags(system::hinting(path)) };
	return self;
}

// FreeType's load flags for fontconfig's hinting: slight hints only vertically, medium and full hint both ways.
fn int load_flags(system::Hinting h) @private {
	int flags = LOAD_RENDER | LOAD_NO_BITMAP;
	switch (h.style) {
		case 0: return flags | LOAD_NO_HINTING;
		case 1: flags |= LOAD_TARGET_LIGHT;
	}
	return h.autohint ? flags | LOAD_FORCE_AUTOHINT : flags;
}

fn float FtFace.units_per_em(&self) @dynamic => self.hb.units_per_em();

fn uint FtFace.glyph_count(&self) @dynamic => self.hb.glyph_count();

fn void FtFace.set_weight(&self, float weight) @dynamic {
	self.hb.set_weight(weight);
	// the coordinates HarfBuzz settled on, in the form FreeType's blend coordinates take, as hb-ft does
	uint count;
	int* coords = hb::font_get_var_coords_normalized(((HbFace*)self.hb.ptr).font, &count);
	if (!count) return;
	@pool() {
		CLong[] fixed = alloc::new_array(tmem, CLong, count);
		for (uint i = 0; i < count; i++) fixed[i] = (CLong)coords[i] << 2; // 2.14 to 16.16
		ft.set_var_blend_coordinates(self.face, count, fixed.ptr);
	};
}

fn void FtFace.set_features(&self, FontFeature[] features) @dynamic => self.hb.set_features(features);

fn bool FtFace.has_color(&self) @dynamic => self.hb.has_color();

fn Bitmap FtFace.render_color(&self, uint id, float size, Allocator allocator) @dynamic {
	return self.hb.render_color(id, size, allocator);
}

fn Metrics FtFace.metrics(&self, float size) @dynamic => self.hb.metrics(size);

fn void FtFace.shape(&self, String s, float size, List{Shaped}* out) @dynamic => self.hb.shape(s, size, out);

fn GlyphBox FtFace.glyph_box(&self, uint id, float size) @dynamic => self.hb.glyph_box(id, size);

fn void FtFace.draw(&self, uint id, float size, GlyphDraw* d) @dynamic => self.hb.draw(id, size, d);

fn Bitmap FtFace.render(&self, uint id, float size, Allocator allocator) @dynamic {
	// 26.6 points at 72 dpi are 26.6 pixels, so fractional sizes stay
	if (ft.set_char_size(self.face, 0, (CLong)(size * 64), 72, 72)) return { };
	if (ft.load_glyph(self.face, id, self.load_flags)) return { };
	FtGlyphSlot* slot = self.face.glyph;
	FtBitmap* src = &slot.bitmap;
	if (src.pixel_mode != PIXEL_MODE_GRAY || !src.width || !src.rows) return { };

	// an empty ring of one pixel, as `Font.rasterize` leaves, so linear sampling at the edges blends with nothing
	Bitmap b = {
		.width = src.width + 2,
		.height = src.rows + 2,
		.left = slot.bitmap_left - 1,
		.top = slot.bitmap_top + 1
	};
	b.pixels = alloc::new_array(allocator, char, (sz)b.width * b.height);
	for (uint row = 0; row < src.rows; row++) {
		b.pixels[(sz)(row + 1) * b.width + 1:src.width] = src.buffer[(sz)row * src.pitch:src.width];
	}
	return b;
}

fn void FtFace.free(&self) @dynamic {
	ft.done_face(self.face);
	self.hb.free();
	alloc::free(self.allocator, self);
}

// Open libfreetype and a library instance once; false, after a warning, when that fails.
fn bool load() @private {
	if (ft.tried) return ft.library != null;
	ft.tried = true;
	DylibHandle? library = os::dlopen_try("libfreetype.so.6");
	if (catch library) {
		logging::warn("no libfreetype.so.6; glyphs are drawn without hinting");
		return false;
	}
	PfnInitFreeType init = (PfnInitFreeType)os::dlsym(library, "FT_Init_FreeType");
	ft.new_face = (PfnNewFace)os::dlsym(library, "FT_New_Face");
	ft.done_face = (PfnDoneFace)os::dlsym(library, "FT_Done_Face");
	ft.set_char_size = (PfnSetCharSize)os::dlsym(library, "FT_Set_Char_Size");
	ft.load_glyph = (PfnLoadGlyph)os::dlsym(library, "FT_Load_Glyph");
	ft.set_var_blend_coordinates = (PfnSetVarBlendCoordinates)os::dlsym(library, "FT_Set_Var_Blend_Coordinates");
	if (!init || !ft.new_face || !ft.done_face || !ft.set_char_size || !ft.load_glyph
		|| !ft.set_var_blend_coordinates) {
		logging::warn("libfreetype lacks a function qbui uses; glyphs are drawn without hinting");
		return false;
	}
	if (init(&ft.library)) {
		ft.library = null;
		logging::warn("FreeType did not start; glyphs are drawn without hinting");
	}
	return ft.library != null;
}
