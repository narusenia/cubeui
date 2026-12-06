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
	return { e.ascender, e.descender, e.line_gap };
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
