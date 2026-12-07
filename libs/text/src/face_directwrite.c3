// The text interface on DirectWrite: glyph bitmaps on Windows, antialiased in grayscale. HarfBuzz still opens, shapes
// and measures the face, so shaping and metrics match the HarfBuzz engine. Without DirectWrite 8.1, faces fall back to
// HarfBuzz. Mirrors dwrite.h, dwrite_2.h and dwrite_3.h where it is used.
module text @feat(WIN32);
import text::logging, text::system, std::os::win32, std::collections::list;

const FILE_ANALYZE @private = 5;
const FACTORY_CREATE_FONT_FILE_REFERENCE @private = 7;
const FACTORY_CREATE_FONT_FACE @private = 9;
const FACTORY2_CREATE_GLYPH_RUN_ANALYSIS @private = 30;
const FACE5_HAS_VARIATIONS @private = 55;
const FACE5_GET_FONT_RESOURCE @private = 56;
const RESOURCE_CREATE_FONT_FACE @private = 13;
const ANALYSIS_GET_ALPHA_TEXTURE_BOUNDS @private = 3;
const ANALYSIS_CREATE_ALPHA_TEXTURE @private = 4;

const CInt TEXTURE_ALIASED_1X1 @private = 0; // one byte a pixel; grayscale with ANTIALIAS_GRAYSCALE
const CInt RENDERING_NATURAL_SYMMETRIC @private = 5;
const CInt MEASURING_NATURAL @private = 0;
const CInt GRID_FIT_DEFAULT @private = 0;
const CInt ANTIALIAS_GRAYSCALE @private = 1;
const uint AXIS_WEIGHT @private = 0x74686777; // 'wght', first letter in the lowest byte

const Win32_GUID IID_FACE5 @private = {
	0x98eff3a5,
	0xb667,
	0x479a,
	{ 0xb1, 0x45, 0xe2, 0xfa, 0x5b, 0x9f, 0xdc, 0x29 }
};

struct GlyphRun @private {
	Com* face;
	float em_size; // pixels, as no transform is given
	uint count;
	ushort* indices;
	float* advances;
	void* offsets;
	Win32_BOOL sideways;
	uint bidi_level;
}

struct AxisValue @private {
	uint tag;
	float value;
}

alias QueryFace5 @private = fn Win32_HRESULT(Com*, Win32_GUID*, Com**);
alias CreateFontFileReference @private = fn Win32_HRESULT(Com*, Win32_WCHAR*, void*, Com**);
alias CreateFontFace @private = fn Win32_HRESULT(Com*, CInt, uint, Com**, uint, CInt, Com**);
alias Analyze @private = fn Win32_HRESULT(Com*, Win32_BOOL*, CInt*, CInt*, uint*);
alias HasVariations @private = fn Win32_BOOL(Com*);
alias CreateVariation @private = fn Win32_HRESULT(Com*, CInt, AxisValue*, uint, Com**);
alias CreateGlyphRunAnalysis @private = fn Win32_HRESULT(
	Com*,
	GlyphRun*,
	void*,
	CInt,
	CInt,
	CInt,
	CInt,
	float,
	float,
	Com**
);
alias GetAlphaTextureBounds @private = fn Win32_HRESULT(Com*, CInt, Win32_RECT*);
alias CreateAlphaTexture @private = fn Win32_HRESULT(Com*, CInt, Win32_RECT*, char*, uint);

<* A face shaped by HarfBuzz and rasterized by DirectWrite. *>
struct DwFace (Face) {
	Allocator allocator;
	Face hb; // an HbFace
	Com* face; // IDWriteFontFace
	Com* resource; // IDWriteFontResource of a variable font, else null
	Com* instance; // `resource` at the weight set last, else null
}

<*
 Open face `index` of the file at `path` with DirectWrite, or with HarfBuzz alone where DirectWrite cannot; see
 `open_face`.
*>
fn Face? open_directwrite(Allocator allocator, String path, uint index) {
	Face hb = open_harfbuzz(allocator, path, index)!;
	Com* face = dwrite_face(path, index);
	if (!face) {
		logging::warn("DirectWrite cannot open %s; its glyphs are drawn by HarfBuzz", path);
		return hb;
	}
	DwFace* self = alloc::new(allocator, DwFace);
	*self = { allocator, hb, face, variable_resource(face), null };
	return self;
}

// Face `index` of the file at `path`, to release; null when DirectWrite is missing or refuses the file.
fn Com* dwrite_face(String path, uint index) @private => @pool() {
	Com* factory = system::factory2();
	if (!factory) return null;
	WString? wide = path.to_temp_wstring();
	if (catch wide) return null;
	Com* file;
	if (system::call(factory, FACTORY_CREATE_FONT_FILE_REFERENCE, CreateFontFileReference, wide, null, &file) < 0) {
		return null;
	}
	defer system::release(file);
	Win32_BOOL supported;
	CInt file_type;
	CInt face_type;
	uint faces;
	if (system::call(file, FILE_ANALYZE, Analyze, &supported, &file_type, &face_type, &faces) < 0 || !supported) {
		return null;
	}
	Com* face;
	if (system::call(factory, FACTORY_CREATE_FONT_FACE, CreateFontFace, face_type, 1, &file, index, 0, &face) < 0) {
		return null;
	}
	return face;
}

// The font resource of a variable `face`, to release; null for other faces and before Windows 10 1803.
fn Com* variable_resource(Com* face) @private {
	Com* face5;
	if (system::call(face, 0, QueryFace5, &IID_FACE5, &face5) < 0) return null;
	defer system::release(face5);
	if (!system::call(face5, FACE5_HAS_VARIATIONS, HasVariations)) return null;
	Com* resource;
	if (system::call(face5, FACE5_GET_FONT_RESOURCE, GetObject, &resource) < 0) return null;
	return resource;
}

fn float DwFace.units_per_em(&self) @dynamic => self.hb.units_per_em();

fn uint DwFace.glyph_count(&self) @dynamic => self.hb.glyph_count();

fn void DwFace.set_weight(&self, float weight) @dynamic {
	self.hb.set_weight(weight);
	if (!self.resource) return;
	AxisValue axis = { AXIS_WEIGHT, weight };
	Com* instance;
	if (system::call(self.resource, RESOURCE_CREATE_FONT_FACE, CreateVariation, 0, &axis, 1, &instance) < 0) return;
	if (self.instance) system::release(self.instance);
	self.instance = instance;
}

fn void DwFace.set_features(&self, FontFeature[] features) @dynamic => self.hb.set_features(features);

fn bool DwFace.has_color(&self) @dynamic => self.hb.has_color();

fn Bitmap DwFace.render_color(&self, uint id, float size, Allocator allocator) @dynamic {
	return self.hb.render_color(id, size, allocator);
}

fn Metrics DwFace.metrics(&self, float size) @dynamic => self.hb.metrics(size);

fn void DwFace.shape(&self, String s, float size, List{Shaped}* out) @dynamic => self.hb.shape(s, size, out);

fn GlyphBox DwFace.glyph_box(&self, uint id, float size) @dynamic => self.hb.glyph_box(id, size);

fn void DwFace.draw(&self, uint id, float size, GlyphDraw* d) @dynamic => self.hb.draw(id, size, d);

fn Bitmap DwFace.render(&self, uint id, float size, Allocator allocator) @dynamic {
	ushort glyph = (ushort)id;
	float advance = 0;
	GlyphRun run = {
		.face = self.instance ?: self.face,
		.em_size = size,
		.count = 1,
		.indices = &glyph,
		.advances = &advance
	};
	Com* analysis;
	Win32_HRESULT result = system::call(
		system::factory2(),
		FACTORY2_CREATE_GLYPH_RUN_ANALYSIS,
		CreateGlyphRunAnalysis,
		&run,
		null,
		RENDERING_NATURAL_SYMMETRIC,
		MEASURING_NATURAL,
		GRID_FIT_DEFAULT,
		ANTIALIAS_GRAYSCALE,
		0f,
		0f,
		&analysis
	);
	if (result < 0) return { };
	defer system::release(analysis);
	Win32_RECT r;
	if (system::call(analysis, ANALYSIS_GET_ALPHA_TEXTURE_BOUNDS, GetAlphaTextureBounds, TEXTURE_ALIASED_1X1, &r) < 0) {
		return { };
	}
	uint w = (uint)(r.right - r.left);
	uint h = (uint)(r.bottom - r.top);
	if (r.right <= r.left || r.bottom <= r.top) return { };

	// an empty ring of one pixel, as `Font.rasterize` leaves, so linear sampling at the edges blends with nothing
	Bitmap b = { .width = w + 2, .height = h + 2, .left = r.left - 1, .top = 1 - r.top };
	b.pixels = alloc::new_array(allocator, char, (sz)b.width * b.height);
	@pool() {
		char[] texture = alloc::new_array(tmem, char, (sz)w * h);
		Win32_HRESULT made = system::call(
			analysis,
			ANALYSIS_CREATE_ALPHA_TEXTURE,
			CreateAlphaTexture,
			TEXTURE_ALIASED_1X1,
			&r,
			texture.ptr,
			(uint)texture.len
		);
		if (made < 0) {
			b.free(allocator);
			return { };
		}
		for (uint row = 0; row < h; row++) b.pixels[(sz)(row + 1) * b.width + 1:w] = texture[(sz)row * w:w];
	};
	return b;
}

fn void DwFace.free(&self) @dynamic {
	if (self.instance) system::release(self.instance);
	if (self.resource) system::release(self.resource);
	system::release(self.face);
	self.hb.free();
	alloc::free(self.allocator, self);
}
