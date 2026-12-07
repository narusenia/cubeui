// The text interface on HarfBuzz: loading, shaping and glyph outlines, everywhere.
module text;
import text::hb, text::logging, std::io, std::math, std::collections::list;

<* A face opened by HarfBuzz. *>
struct HbFace (Face) {
	Allocator allocator;
	void* blob; // the file, mapped by HarfBuzz
	void* face;
	void* font;
	void* draw_funcs;
	hb::Feature[FONT_FEATURES] features;
	uint feature_count;
}

<* Open face `index` of the file at `path` with HarfBuzz; see `open_face`. *>
fn Face? open_harfbuzz(Allocator allocator, String path, uint index) {
	HbFace* self = alloc::new(allocator, HbFace);
	self.allocator = allocator;
	@pool() {
		self.blob = hb::blob_create_from_file_or_fail(path.zstr_tcopy());
	};
	if (!self.blob) {
		logging::error("cannot read font %s", path);
		self.free();
		return file::is_file(path) ? io::UNKNOWN_ERROR~ : io::FILE_NOT_FOUND~;
	}
	self.face = hb::face_create(self.blob, index);
	if (hb::face_get_glyph_count(self.face) == 0) {
		logging::error("%s has no glyphs in face %d", path, index);
		self.free();
		return FONT_INVALID~;
	}
	self.font = hb::font_create(self.face);
	self.draw_funcs = new_draw_funcs();
	return self;
}

fn float HbFace.units_per_em(&self) @dynamic => hb::face_get_upem(self.face);

fn uint HbFace.glyph_count(&self) @dynamic => hb::face_get_glyph_count(self.face);

fn void HbFace.set_weight(&self, float weight) @dynamic {
	Variation v = { hb::TAG_WGHT, weight };
	hb::font_set_variations(self.font, &v, 1);
}

fn void HbFace.set_features(&self, FontFeature[] features) @dynamic {
	self.feature_count = (uint)math::min(features.len, (sz)FONT_FEATURES);
	for (uint i = 0; i < self.feature_count; i++) self.features[i] = {
		features[i].tag,
		features[i].value,
		0,
		uint::max
	};
}

fn Metrics HbFace.metrics(&self, float size) @dynamic {
	FontExtents e;
	hb::font_get_h_extents(self.font, &e);
	// the post table's values, or HarfBuzz's guesses from the font's size where it has none
	int position;
	int thickness;
	hb::ot_metrics_get_position_with_fallback(self.font, hb::METRICS_UNDERLINE_OFFSET, &position);
	hb::ot_metrics_get_position_with_fallback(self.font, hb::METRICS_UNDERLINE_SIZE, &thickness);
	return { e.ascender, e.descender, e.line_gap, position, thickness };
}

fn void HbFace.shape(&self, String s, float size, List{Shaped}* out) @dynamic {
	if (!has_rtl(s)) {
		shape_hb_run(self, s, { 0, s.len, 0 }, out);
		return;
	}
	@pool() {
		foreach (run : bidi_runs(s, tmem)) shape_hb_run(self, s, run, out);
	};
}

// Append the glyphs of `run` of `s`, in visual order, with the rest of `s` as context; clusters are offsets in `s`.
fn void shape_hb_run(HbFace* self, String s, BidiRun run, List{Shaped}* out) @private {
	void* buffer = hb::buffer_create();
	defer hb::buffer_destroy(buffer);
	hb::buffer_add_utf8(buffer, s.ptr, (CInt)s.len, (uint)run.start, (CInt)(run.end - run.start));
	hb::buffer_set_direction(buffer, run.rtl() ? hb::DIRECTION_RTL : hb::DIRECTION_LTR);
	hb::buffer_guess_segment_properties(buffer);
	hb::shape(self.font, buffer, &self.features, self.feature_count);

	uint count;
	GlyphInfo* infos = hb::buffer_get_glyph_infos(buffer, &count);
	GlyphPosition* positions = hb::buffer_get_glyph_positions(buffer, &count);
	for (uint i = 0; i < count; i++) {
		out.push(
			{
				infos[i].codepoint,
				infos[i].cluster,
				positions[i].x_advance,
				positions[i].x_offset,
				positions[i].y_offset
			}
		);
	}
}

fn GlyphBox HbFace.glyph_box(&self, uint id, float size) @dynamic {
	GlyphExtents e;
	hb::font_get_glyph_extents(self.font, id, &e);
	return { e.x_bearing, e.y_bearing, e.width, e.height };
}

fn void HbFace.draw(
	&self,
	uint id,
	float size,
	GlyphDraw* d
) @dynamic => hb::font_draw_glyph(self.font, id, self.draw_funcs, d);

fn bool HbFace.has_color(&self) @dynamic => hb::ot_color_has_layers(self.face) || hb::ot_color_has_png(self.face);

fn Bitmap HbFace.render_color(&self, uint id, float size, Allocator allocator) @dynamic {
	float k = size / self.units_per_em();
	if (hb::ot_color_has_png(self.face)) {
		void* blob = hb::ot_color_glyph_reference_png(self.font, id);
		defer hb::blob_destroy(blob);
		uint length;
		char* data = hb::blob_get_data(blob, &length);
		if (length) return png_bitmap(data[:length], self.glyph_box(id, size), k, allocator);
	}
	return hb::ot_color_has_layers(self.face) ? layers_bitmap(self, id, size, allocator) : (Bitmap) { };
}

// Glyph `id` painted from its COLR layers in the colors of the first palette.
fn Bitmap layers_bitmap(HbFace* self, uint id, float size, Allocator allocator) @private => @pool() {
	float k = size / self.units_per_em();
	uint count = hb::ot_color_glyph_get_layers(self.face, id, 0, null, null);
	if (!count) return (Bitmap) { };
	hb::ColorLayer[] layers = mem::temp_array(hb::ColorLayer, count);
	hb::ot_color_glyph_get_layers(self.face, id, 0, &count, layers.ptr);
	uint colors = hb::ot_color_palette_get_colors(self.face, 0, 0, null, null);
	uint[] palette = mem::temp_array(uint, (sz)colors + 1);
	hb::ot_color_palette_get_colors(self.face, 0, 0, &colors, palette.ptr);

	Bitmap b = box_bitmap(layers_box(self, layers), k, 4, allocator);
	if (!b.pixels.len) return b;
	char[] coverage = mem::temp_array(char, (sz)b.width * b.height);
	foreach (layer : layers) {
		GlyphDraw d = { .k = k, .dx = (float)-b.left, .dy = (float)b.top };
		d.raster.init(tmem, b.width, b.height);
		self.draw(layer.glyph, size, &d);
		coverage[..] = 0;
		d.raster.fill(coverage);
		// hb_color_t is BGRA from the high byte down; the text color is not known here, so black stands in
		uint c = layer.color_index < colors ? palette[layer.color_index] : 0xFF;
		blend_coverage(&b, coverage, { (char)(c >> 8), (char)(c >> 16), (char)(c >> 24), (char)c });
	}
	return b;
}

// The box that holds every layer, in font units.
fn GlyphBox layers_box(HbFace* self, hb::ColorLayer[] layers) @private {
	float left = float::max;
	float top = -float::max;
	float right = -float::max;
	float bottom = float::max;
	foreach (layer : layers) {
		GlyphBox e = self.glyph_box(layer.glyph, 0);
		if (e.width == 0 || e.height == 0) continue;
		left = math::min(left, e.x_bearing);
		top = math::max(top, e.y_bearing);
		right = math::max(right, e.x_bearing + e.width);
		bottom = math::min(bottom, e.y_bearing + e.height);
	}
	if (left > right) return { };
	return { left, top, right - left, bottom - top };
}

fn void HbFace.free(&self) @dynamic {
	if (self.draw_funcs) hb::draw_funcs_destroy(self.draw_funcs);
	if (self.font) hb::font_destroy(self.font);
	if (self.face) hb::face_destroy(self.face);
	if (self.blob) hb::blob_destroy(self.blob);
	alloc::free(self.allocator, self);
}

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
