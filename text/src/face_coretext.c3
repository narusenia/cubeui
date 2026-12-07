// The text interface on CoreText: loading, shaping and glyph outlines on macOS. Fonts are made at the size the text is
// set at, so CoreText applies the face's optical size and tracking, and lengths are scaled back to font units.
module text @feat(DARWIN) @link("CoreText.framework", "CoreFoundation.framework", "CoreGraphics.framework");
import text::logging, text::system, std::io, std::math, std::collections::list;

<* A face opened by CoreText. *>
struct CtFace (Face) {
	Allocator allocator;
	void* weighted; // CTFont at the weight asked for
	void* base; // `weighted` with the features asked for
	FontFeature[FONT_FEATURES] features;
	usz feature_count;
	float upem;
	SizedFont[4] sized; // `base` at the sizes asked for lately
	uint next; // the entry of `sized` replaced next
}

<* A CTFont at a size in pixels, and the attributes that set text in it. *>
struct SizedFont {
	float size;
	void* font;
	void* attributes;
}

<* Open face `index` of the file at `path` with CoreText; see `open_face`. *>
fn Face? open_coretext(Allocator allocator, String path, uint index) {
	if (!file::is_file(path)) {
		logging::error("cannot read font %s", path);
		return io::FILE_NOT_FOUND~;
	}
	void* url = cf_url_create_from_file_system_representation(null, path.ptr, path.len, false);
	if (!url) return io::UNKNOWN_ERROR~;
	defer cf_release(url);
	void* faces = ct_font_manager_create_font_descriptors_from_url(url);
	long count = faces ? cf_array_get_count(faces) : 0;
	defer if (faces) cf_release(faces);
	if (index >= count) {
		logging::error("%s has no glyphs in face %d", path, index);
		return FONT_INVALID~;
	}

	void* probe = ct_font_create_with_font_descriptor(cf_array_get_value_at_index(faces, index), 1, null);
	defer cf_release(probe);
	if (ct_font_get_glyph_count(probe) == 0) {
		logging::error("%s has no glyphs in face %d", path, index);
		return FONT_INVALID~;
	}
	CtFace* self = alloc::new(allocator, CtFace);
	self.allocator = allocator;
	self.upem = ct_font_get_units_per_em(probe);
	// at its units per em, so the size-independent values (vertical metrics) come in font units
	self.weighted = ct_font_create_copy_with_attributes(probe, self.upem, null, null);
	self.base = cf_retain(self.weighted);
	return self;
}

fn float CtFace.units_per_em(&self) @dynamic => self.upem;

fn uint CtFace.glyph_count(&self) @dynamic => (uint)ct_font_get_glyph_count(self.base);

// The face at `size` pixels, made on first use and kept with a few other sizes.
fn SizedFont* sized(CtFace* self, float size) @private {
	foreach (&entry : self.sized) if (entry.font && entry.size == size) return entry;
	SizedFont* entry = &self.sized[self.next];
	self.next = (self.next + 1) % (uint)self.sized.len;
	release(entry);
	void* font = ct_font_create_copy_with_attributes(self.base, size, null, null);
	*entry = { size, font, dictionary(font_attribute, font) };
	return entry;
}

fn void* at(CtFace* self, float size) @private => sized(self, size).font;

fn void release(SizedFont* entry) @private {
	if (entry.attributes) cf_release(entry.attributes);
	if (entry.font) cf_release(entry.font);
	*entry = { };
}

fn void forget_sizes(CtFace* self) @private {
	foreach (&entry : self.sized) release(entry);
}

fn void CtFace.set_weight(&self, float weight) @dynamic {
	int[2] tags = { 0x77676874, 0x77647468 }; // 'wght', 'wdth'
	// CoreText drops a value equal to the axis default and keeps the file's own instance, which for SFNS.ttf is
	// wght 31, almost the thinnest, and on macOS 15 also wdth 30, the narrowest; a value just off the default is kept
	double[2] values = { weight + 0.001, 100.001 };
	void*[2] axes;
	void*[2] numbers;
	for (int i = 0; i < 2; i++) {
		axes[i] = cf_number_create(null, NUMBER_SINT32, &tags[i]);
		numbers[i] = cf_number_create(null, NUMBER_FLOAT64, &values[i]);
	}
	void* variation = cf_dictionary_create(
		null,
		&axes,
		&numbers,
		2,
		&cf_type_dictionary_key_callbacks,
		&cf_type_dictionary_value_callbacks
	);
	void* attributes = dictionary(variation_attribute, variation);
	void* descriptor = ct_font_descriptor_create_with_attributes(attributes);
	void* font = ct_font_create_copy_with_attributes(self.weighted, self.upem, null, descriptor);
	foreach (object : (void*[]) { axes[0], axes[1], numbers[0], numbers[1], variation, attributes, descriptor }) {
		cf_release(object);
	}
	if (!font) return;
	cf_release(self.weighted);
	self.weighted = font;
	apply_features(self);
}

fn void CtFace.set_features(&self, FontFeature[] features) @dynamic {
	self.feature_count = (usz)math::min(features.len, (sz)FONT_FEATURES);
	self.features[:self.feature_count] = features[:self.feature_count];
	apply_features(self);
}

// Remake `base` from `weighted` with the features; settings added to a font cannot be taken off it again.
fn void apply_features(CtFace* self) @private {
	FontFeature[] features = self.features[:self.feature_count];
	void*[FONT_FEATURES] settings;
	usz count = features.len;
	for (usz i = 0; i < count; i++) {
		char[4] tag = {
			(char)(features[i].tag >> 24),
			(char)(features[i].tag >> 16),
			(char)(features[i].tag >> 8),
			(char)features[i].tag
		};
		int value = (int)features[i].value;
		void*[2] keys = { open_type_feature_tag, open_type_feature_value };
		void*[2] values = {
			cf_string_create_with_bytes(null, &tag, 4, UTF8_ENCODING, false),
			cf_number_create(null, NUMBER_SINT32, &value)
		};
		settings[i] = cf_dictionary_create(
			null,
			&keys,
			&values,
			2,
			&cf_type_dictionary_key_callbacks,
			&cf_type_dictionary_value_callbacks
		);
		foreach (object : values) cf_release(object);
	}
	void* array = cf_array_create(null, &settings, (long)count, &cf_type_array_callbacks);
	for (usz i = 0; i < count; i++) cf_release(settings[i]);
	void* attributes = dictionary(feature_settings_attribute, array);
	void* descriptor = ct_font_descriptor_create_with_attributes(attributes);
	void* font = ct_font_create_copy_with_attributes(self.weighted, self.upem, null, descriptor);
	foreach (object : (void*[]) { array, attributes, descriptor }) cf_release(object);
	if (!font) return;
	cf_release(self.base);
	self.base = font;
	forget_sizes(self);
}

fn Metrics CtFace.metrics(&self, float size) @dynamic {
	// CoreText scales these from 16.16 fixed point at size 1; the font stores whole units
	return {
		(float)math::round(ct_font_get_ascent(self.base)),
		(float)-math::round(ct_font_get_descent(self.base)),
		(float)math::round(ct_font_get_leading(self.base)),
		(float)math::round(ct_font_get_underline_position(self.base)),
		(float)math::round(ct_font_get_underline_thickness(self.base))
	};
}

fn void CtFace.shape(&self, String s, float size, List{Shaped}* out) @dynamic {
	if (!s.len || size <= 0) return;
	void* string = cf_string_create_with_bytes_no_copy(null, s.ptr, s.len, UTF8_ENCODING, false, cf_allocator_null);
	if (!string) return; // not UTF-8
	SizedFont* entry = sized(self, size);
	void* text = cf_attributed_string_create(null, string, entry.attributes);
	void* line = ct_line_create_with_attributed_string(text);
	defer foreach (object : (void*[]) { line, text, string }) cf_release(object);

	// UTF-16 has no more code units than UTF-8 has bytes
	uint[256] small;
	uint[] bytes = s.len < small.len ? small[:s.len + 1] : alloc::new_array(mem, uint, s.len + 1);
	defer if (bytes.ptr != &small) free(bytes.ptr);
	utf16_to_bytes(s, bytes);
	void* runs = ct_line_get_glyph_runs(line);
	double pen = 0;
	for (long i = 0; i < cf_array_get_count(runs); i++) {
		pen = shape_run(entry.font, (double)self.upem / size, cf_array_get_value_at_index(runs, i), bytes, pen, out);
	}
}

// Append the glyphs of `run`, whose positions are from the start of the line, scaled by `units` from pixels to font
// units; returns the pen after them. Glyphs CoreText took from another font than `font` come as 0, so the fallback
// chain shapes those characters.
fn double shape_run(void* font, double units, void* run, uint[] bytes, double pen, List{Shaped}* out) @private {
	long count = ct_run_get_glyph_count(run);
	if (count <= 0) return pen;
	void* run_font = cf_dictionary_get_value(ct_run_get_attributes(run), font_attribute);
	bool foreign = !run_font || !same_font(run_font, font);
	// CoreText usually lends its own arrays; when it cannot, copy them out
	CFRange all = { 0, 0 };
	ushort* glyphs = ct_run_get_glyphs_ptr(run);
	bool own_glyphs = !glyphs;
	if (own_glyphs) {
		glyphs = malloc(ushort::size * count);
		ct_run_get_glyphs(run, all, glyphs);
	}
	defer if (own_glyphs) free(glyphs);
	CGPoint* positions = ct_run_get_positions_ptr(run);
	bool own_positions = !positions;
	if (own_positions) {
		positions = malloc(CGPoint::size * count);
		ct_run_get_positions(run, all, positions);
	}
	defer if (own_positions) free(positions);
	CGSize* advances = ct_run_get_advances_ptr(run);
	bool own_advances = !advances;
	if (own_advances) {
		advances = malloc(CGSize::size * count);
		ct_run_get_advances(run, all, advances);
	}
	defer if (own_advances) free(advances);
	long* indices = ct_run_get_string_indices_ptr(run);
	bool own_indices = !indices;
	if (own_indices) {
		indices = malloc(long::size * count);
		ct_run_get_string_indices(run, all, indices);
	}
	defer if (own_indices) free(indices);

	for (long i = 0; i < count; i++) {
		out.push(
			{
				foreign ? 0 : glyphs[i],
				bytes[indices[i]],
				(float)(advances[i].width * units),
				(float)((positions[i].x - pen) * units),
				(float)(positions[i].y * units)
			}
		);
		pen += advances[i].width;
	}
	return pen;
}

<* Write into `offsets` the byte offset in `s` of each UTF-16 code unit of it, then one past the end. *>
fn void utf16_to_bytes(String s, uint[] offsets) {
	usz unit = 0;
	for (usz i = 0; i < s.len;) {
		char lead = s[i];
		usz length = lead < 0x80 ? 1 : lead < 0xE0 ? 2 : lead < 0xF0 ? 3 : 4;
		offsets[unit++] = (uint)i;
		if (length == 4) offsets[unit++] = (uint)i; // a surrogate pair
		i += length;
	}
	offsets[unit] = (uint)s.len;
}

fn GlyphBox CtFace.glyph_box(&self, uint id, float size) @dynamic {
	if (size <= 0) return { };
	ushort glyph = (ushort)id;
	CGRect r;
	ct_font_get_bounding_rects_for_glyphs(at(self, size), 0, &glyph, &r, 1);
	double units = (double)self.upem / size;
	return { (float)(r.x * units), (float)((r.y + r.h) * units), (float)(r.w * units), (float)(-r.h * units) };
}

fn bool CtFace.has_color(&self) @dynamic => (ct_font_get_symbolic_traits(self.base) & TRAIT_COLOR_GLYPHS) != 0;

fn Bitmap CtFace.render_color(&self, uint id, float size, Allocator allocator) @dynamic {
	if (size <= 0) return { };
	Bitmap b = box_bitmap(self.glyph_box(id, size), size / self.upem, 4, allocator);
	if (!b.pixels.len) return b;
	void* space = cg_color_space_create_device_rgb();
	void* context = cg_bitmap_context_create(
		b.pixels.ptr,
		b.width,
		b.height,
		8,
		(usz)b.width * 4,
		space,
		PREMULTIPLIED_LAST
	);
	cg_color_space_release(space);
	if (!context) return b;
	ushort glyph = (ushort)id;
	// CoreGraphics counts y up from the bottom row; the pen sits `left` px right of it and `top` px below the top
	CGPoint pen = { (double)-b.left, (double)b.height - (double)b.top };
	ct_font_draw_glyphs(at(self, size), &glyph, &pen, 1, context);
	cg_context_release(context);
	if (all_black(b.pixels)) {
		// an outline glyph of a font with color ones draws in the default black; the caller draws it in the text color
		alloc::free(allocator, b.pixels.ptr);
		return { };
	}
	for (sz i = 0; i < b.pixels.len; i += 4) {
		float a = b.pixels[i + 3];
		if (a == 0 || a == 255) continue;
		for (sz c = i; c < i + 3; c++) b.pixels[c] = (char)math::min(255f, math::round((float)b.pixels[c] * 255f / a));
	}
	return b;
}

// Whether RGBA `pixels` show nothing but black, at any coverage.
fn bool all_black(char[] pixels) @private {
	for (sz i = 0; i < pixels.len; i += 4) if (pixels[i] || pixels[i + 1] || pixels[i + 2]) return false;
	return true;
}

fn void CtFace.draw(&self, uint id, float size, GlyphDraw* d) @dynamic {
	if (size <= 0) return;
	void* path = ct_font_create_path_for_glyph(at(self, size), (ushort)id, null);
	if (!path) return;
	// the path is in pixels at `size`; GlyphDraw takes font units
	PathDraw draw = { d, (double)self.upem / size };
	cg_path_apply(path, &draw, &draw_element);
	cg_path_release(path);
}

// A glyph outline on its way from CoreText's pixels to a GlyphDraw in font units.
struct PathDraw @private {
	GlyphDraw* d;
	double units;
}

fn void draw_element(void* data, CGPathElement* e) @private {
	PathDraw* draw = data;
	GlyphDraw* d = draw.d;
	CGPoint[3] p;
	for (int i = 0; i < (e.type == 3 ? 3 : e.type == 2 ? 2 : 1); i++) {
		if (e.type == 4) break;
		p[i] = { e.points[i].x * draw.units, e.points[i].y * draw.units };
	}
	switch (e.type) {
		case 0: d.raster.move_to(d.x((float)p[0].x), d.y((float)p[0].y));
		case 1: d.raster.line_to(d.x((float)p[0].x), d.y((float)p[0].y));
		case 2: d.raster.quadratic_to(d.x((float)p[0].x), d.y((float)p[0].y), d.x((float)p[1].x), d.y((float)p[1].y));
		case 3:
			d.raster.cubic_to(
				d.x((float)p[0].x),
				d.y((float)p[0].y),
				d.x((float)p[1].x),
				d.y((float)p[1].y),
				d.x((float)p[2].x),
				d.y((float)p[2].y)
			);
		case 4: d.raster.close();
	}
}

fn void CtFace.free(&self) @dynamic {
	forget_sizes(self);
	cf_release(self.base);
	cf_release(self.weighted);
	alloc::free(self.allocator, self);
}

// Whether CoreText set a run in `font`: the same object, or a copy it made of the same face, as it does for some
// color fonts.
fn bool same_font(void* run_font, void* font) @private {
	if (cf_equal(run_font, font)) return true;
	void* a = system::ct_font_copy_postscript_name(run_font);
	void* b = system::ct_font_copy_postscript_name(font);
	defer foreach (name : (void*[]) { a, b }) if (name) cf_release(name);
	return a && b && cf_equal(a, b);
}

// A dictionary of one key and value, retained by it.
fn void* dictionary(void* key, void* value) @private {
	return cf_dictionary_create(
		null,
		&key,
		&value,
		1,
		&cf_type_dictionary_key_callbacks,
		&cf_type_dictionary_value_callbacks
	);
}

// CoreFoundation, CoreGraphics and CoreText declarations used above, as in their headers.

struct CFRange @private {
	long location, length;
}

struct CGPoint @private {
	double x, y;
}

struct CGSize @private {
	double width, height;
}

struct CGRect @private {
	double x, y, w, h;
}

struct CGPathElement @private {
	int type;
	CGPoint* points;
}

const uint UTF8_ENCODING @private = 0x08000100;
const long NUMBER_SINT32 @private = 3;
const long NUMBER_FLOAT64 @private = 13;

extern char[64] cf_type_dictionary_key_callbacks @cname("kCFTypeDictionaryKeyCallBacks");
extern char[64] cf_type_dictionary_value_callbacks @cname("kCFTypeDictionaryValueCallBacks");
extern void* font_attribute @cname("kCTFontAttributeName");
extern void* variation_attribute @cname("kCTFontVariationAttribute");
extern void* feature_settings_attribute @cname("kCTFontFeatureSettingsAttribute");
extern void* open_type_feature_tag @cname("kCTFontOpenTypeFeatureTag");
extern void* open_type_feature_value @cname("kCTFontOpenTypeFeatureValue");
extern char[64] cf_type_array_callbacks @cname("kCFTypeArrayCallBacks");
extern fn void* cf_array_create(void* allocator, void** values, long count, void* callbacks) @cname("CFArrayCreate");

extern fn void cf_release(void* object) @cname("CFRelease");
extern fn void* cf_retain(void* object) @cname("CFRetain");
extern fn bool cf_equal(void* a, void* b) @cname("CFEqual");
extern fn long cf_array_get_count(void* array) @cname("CFArrayGetCount");
extern fn void* cf_array_get_value_at_index(void* array, long index) @cname("CFArrayGetValueAtIndex");
extern fn void* cf_dictionary_create(
	void* allocator,
	void** keys,
	void** values,
	long count,
	void* key_callbacks,
	void* value_callbacks
) @cname("CFDictionaryCreate");
extern fn void* cf_dictionary_get_value(void* dictionary, void* key) @cname("CFDictionaryGetValue");
extern fn void* cf_number_create(void* allocator, long type, void* value) @cname("CFNumberCreate");
extern fn void* cf_string_create_with_bytes(
	void* allocator,
	char* bytes,
	long length,
	uint encoding,
	bool external
) @cname("CFStringCreateWithBytes");
extern fn void* cf_string_create_with_bytes_no_copy(
	void* allocator,
	char* bytes,
	long length,
	uint encoding,
	bool external,
	void* deallocator
) @cname("CFStringCreateWithBytesNoCopy");
extern void* cf_allocator_null @cname("kCFAllocatorNull");
extern fn void* cf_attributed_string_create(
	void* allocator,
	void* string,
	void* attributes
) @cname("CFAttributedStringCreate");
extern fn void* cf_url_create_from_file_system_representation(
	void* allocator,
	char* path,
	long length,
	bool directory
) @cname("CFURLCreateFromFileSystemRepresentation");
extern fn void* ct_font_manager_create_font_descriptors_from_url(
	void* url
) @cname("CTFontManagerCreateFontDescriptorsFromURL");
extern fn void* ct_font_create_with_font_descriptor(
	void* descriptor,
	double size,
	void* matrix
) @cname("CTFontCreateWithFontDescriptor");
extern fn void* ct_font_create_copy_with_attributes(
	void* font,
	double size,
	void* matrix,
	void* descriptor
) @cname("CTFontCreateCopyWithAttributes");
extern fn void* ct_font_descriptor_create_with_attributes(
	void* attributes
) @cname("CTFontDescriptorCreateWithAttributes");
extern fn long ct_font_get_glyph_count(void* font) @cname("CTFontGetGlyphCount");
extern fn uint ct_font_get_units_per_em(void* font) @cname("CTFontGetUnitsPerEm");
extern fn double ct_font_get_ascent(void* font) @cname("CTFontGetAscent");
extern fn double ct_font_get_descent(void* font) @cname("CTFontGetDescent");
extern fn double ct_font_get_leading(void* font) @cname("CTFontGetLeading");
const uint TRAIT_COLOR_GLYPHS = 1 << 13; // kCTFontTraitColorGlyphs
const uint PREMULTIPLIED_LAST = 1; // kCGImageAlphaPremultipliedLast
extern fn double ct_font_get_underline_position(void* font) @cname("CTFontGetUnderlinePosition");
extern fn double ct_font_get_underline_thickness(void* font) @cname("CTFontGetUnderlineThickness");
extern fn uint ct_font_get_symbolic_traits(void* font) @cname("CTFontGetSymbolicTraits");
extern fn void ct_font_draw_glyphs(
	void* font,
	ushort* glyphs,
	CGPoint* positions,
	usz count,
	void* context
) @cname("CTFontDrawGlyphs");
extern fn void* cg_color_space_create_device_rgb() @cname("CGColorSpaceCreateDeviceRGB");
extern fn void cg_color_space_release(void* space) @cname("CGColorSpaceRelease");
extern fn void* cg_bitmap_context_create(
	void* data,
	usz width,
	usz height,
	usz bits_per_component,
	usz bytes_per_row,
	void* space,
	uint info
) @cname("CGBitmapContextCreate");
extern fn void cg_context_release(void* context) @cname("CGContextRelease");
extern fn CGRect ct_font_get_bounding_rects_for_glyphs(
	void* font,
	uint orientation,
	ushort* glyphs,
	CGRect* rects,
	long count
) @cname("CTFontGetBoundingRectsForGlyphs");
extern fn void* ct_font_create_path_for_glyph(
	void* font,
	ushort glyph,
	void* matrix
) @cname("CTFontCreatePathForGlyph");
extern fn void* ct_line_create_with_attributed_string(void* text) @cname("CTLineCreateWithAttributedString");
extern fn void* ct_line_get_glyph_runs(void* line) @cname("CTLineGetGlyphRuns");
extern fn long ct_run_get_glyph_count(void* run) @cname("CTRunGetGlyphCount");
extern fn void* ct_run_get_attributes(void* run) @cname("CTRunGetAttributes");
extern fn ushort* ct_run_get_glyphs_ptr(void* run) @cname("CTRunGetGlyphsPtr");
extern fn CGPoint* ct_run_get_positions_ptr(void* run) @cname("CTRunGetPositionsPtr");
extern fn CGSize* ct_run_get_advances_ptr(void* run) @cname("CTRunGetAdvancesPtr");
extern fn long* ct_run_get_string_indices_ptr(void* run) @cname("CTRunGetStringIndicesPtr");
extern fn void ct_run_get_glyphs(void* run, CFRange range, ushort* buffer) @cname("CTRunGetGlyphs");
extern fn void ct_run_get_positions(void* run, CFRange range, CGPoint* buffer) @cname("CTRunGetPositions");
extern fn void ct_run_get_advances(void* run, CFRange range, CGSize* buffer) @cname("CTRunGetAdvances");
extern fn void ct_run_get_string_indices(void* run, CFRange range, long* buffer) @cname("CTRunGetStringIndices");
extern fn void cg_path_apply(void* path, void* info, CGPathApplierFn function) @cname("CGPathApply");
extern fn void cg_path_release(void* path) @cname("CGPathRelease");

alias CGPathApplierFn @private = fn void(void* info, CGPathElement* element);
