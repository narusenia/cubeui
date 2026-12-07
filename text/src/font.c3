// Fonts, their fallback chains, shaping and rasterizing. Sizes are in pixels; faces work in font units, converted here.
module text;
import text::hb, text::logging, text::system, std::io, std::math, std::collections::list, std::collections::map;

// c3fmt off: c3fmt 0.3.4 does not know `excuse` and indents it
<* The file has no glyphs, so it is not a font qbui can use. *>
excuse FONT_INVALID;
// c3fmt on

<*
 A font face, opened by an engine, and the fonts tried after it for characters it lacks: the fallback chain the first
 font owns.
*>
struct Font {
	Allocator allocator;
	String path;
	uint index; // face in a collection file
	Engine engine; // the fallbacks use the first font's
	Face face;
	float units_per_em;
	float weight; // of a variable font; the fallbacks follow the first font's
	bool color; // the face has color glyphs; see `rasterize_color`
	FontFeature[FONT_FEATURES] features; // the fallbacks follow the first font's
	usz feature_count;
	float tab_stop; // on the first font: spaces between tab stops; 0 = TAB_STOP
	ushort id; // place in the fallback chain, 0 for the first font; part of the atlas key
	ushort chain; // which chain this is among those sharing an atlas, below 128; part of the atlas key
	Font* fallback; // the next font in the chain
	bool system_fallback; // on the first font: when the chain lacks a character, add an installed font that has it
	HashMap{String, Glyph[]} shaped; // on the first font: what `shape` gave, by size and text
	ulong shapes; // on the first font: texts shaped because the cache did not have them
}

<* Tab stops are this many spaces apart unless `Font.set_tab_stop` says otherwise. *>
const float TAB_STOP = 4;

<* Lines a font chain keeps shaped before its cache starts over. *>
const sz SHAPE_CACHE_LIMIT = 4096;

<* Vertical metrics in pixels. The descender is negative, as in the font. *>
struct Metrics {
	float ascender, descender, line_gap;
	float underline_position; // the top of the underline from the baseline, negative below it
	float underline_thickness;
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
 Load face `index` of the font file at `path` with `engine`, with system fallback on; release it with `free`, which
 also frees the fallback chain. Memory the font keeps comes from `allocator`.
*>
fn Font*? Font.load(&self, Allocator allocator, String path, uint index = 0, Engine engine = DEFAULT_ENGINE) {
	*self = { .allocator = allocator, .index = index, .engine = engine, .system_fallback = true };
	self.face = open_face(allocator, path, index, engine)!;
	self.shaped.init(allocator);
	self.path = path.copy(allocator);
	self.units_per_em = self.face.units_per_em();
	self.color = &self.face.has_color && self.face.has_color();
	self.set_weight(400);
	logging::info(
		"loaded %s with %s: %d glyphs, %d units per em",
		path,
		engine,
		self.face.glyph_count(),
		self.units_per_em
	);
	return self;
}

<*
 Load the installed font named `name` (see `system::find`), with system fallback on. NOT_FOUND when no installed
 font has that name, which is always so where qbui cannot look fonts up yet.
*>
fn Font*? Font.load_system(&self, Allocator allocator, String name, Engine engine = DEFAULT_ENGINE) => @pool() {
	SystemFont found = system::find(tmem, name)!;
	return self.load(allocator, found.path, face_index(found)!, engine);
}

<* Load the font the system shows its own interface in, with system fallback on; NOT_FOUND as in `load_system`. *>
fn Font*? Font.load_system_ui(&self, Allocator allocator, Engine engine = DEFAULT_ENGINE) => @pool() {
	SystemFont found = system::ui(tmem)!;
	return self.load(allocator, found.path, face_index(found)!, engine);
}

<* Load the font file at `path` as the last fallback of this chain; this font frees it. *>
fn Font*? Font.add_fallback(&self, String path, uint index = 0) {
	Font* f = alloc::new(self.allocator, Font);
	if (catch err = f.load(self.allocator, path, index, self.engine)) {
		alloc::free(self.allocator, f);
		return err~;
	}
	append(self, f);
	forget_shapes(self);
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
	f.chain = self.chain;
	f.system_fallback = false;
	f.set_weight(self.weight);
	f.set_features(self.features[:self.feature_count]);
	last.fallback = f;
}

// The face of a collection file that has the PostScript name, the first without one; NOT_FOUND when none has.
fn uint? face_index(SystemFont found) @private {
	if (!found.postscript_name.len) return 0; // the system gave no name; the first face is all that can be told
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

<* Turn system fallback on or off for this chain; turning it on shapes again what lacked characters before. *>
fn void Font.set_system_fallback(&self, bool on) {
	if (on && !self.system_fallback) forget_shapes(self);
	self.system_fallback = on;
}

<*
 Weight of a variable font, 100 (thin) to 900 (black), for this font and the fallbacks after it, including those
 added later. Fonts without a weight axis ignore it. Loading sets 400.
*>
fn void Font.set_weight(&self, float weight) {
	for (Font* f = self; f; f = f.fallback) {
		f.weight = weight;
		f.face.set_weight(weight);
		forget_shapes(f);
	}
}

<*
 OpenType features, such as `text::feature("liga", 0)`, for this font and the fallbacks after it, including those
 added later; they replace those set before, and past FONT_FEATURES are ignored. Loading sets none.
*>
fn void Font.set_features(&self, FontFeature[] features) {
	usz count = (usz)math::min(features.len, (sz)FONT_FEATURES);
	for (Font* f = self; f; f = f.fallback) {
		f.features[:count] = features[:count];
		f.feature_count = count;
		f.face.set_features(features[:count]);
		forget_shapes(f);
	}
}

<*
 Put tab stops `spaces` spaces of this font apart, in the text it shapes from now on.
 @require spaces > 0
*>
fn void Font.set_tab_stop(&self, float spaces) {
	self.tab_stop = spaces;
	forget_shapes(self);
}

<*
 Number this chain `chain` among the chains that share one atlas, for it and its fallbacks, including those added
 later. Loading sets 0.
 @require chain < 128 : "the atlas keeps the top bit of its keys for other users"
*>
fn void Font.set_chain(&self, ushort chain) {
	for (Font* f = self; f; f = f.fallback) f.chain = chain;
}

<* Release the face and free the fallback chain. *>
fn void Font.free(&self) {
	if (self.fallback) {
		Font* next = self.fallback;
		next.free();
		alloc::free(self.allocator, next);
	}
	if (self.face) self.face.free();
	forget_shapes(self);
	self.shaped.free();
	if (self.path.len) self.path.free(self.allocator);
	*self = { };
}

<* Vertical metrics at `size` pixels. *>
fn Metrics Font.metrics(&self, float size) {
	Metrics m = self.face.metrics(size);
	float k = size / self.units_per_em;
	return { m.ascender * k, m.descender * k, m.line_gap * k, m.underline_position * k, m.underline_thickness * k };
}

<*
 Shape `s` at `size` pixels into glyphs, in visual order. Characters this font lacks are shaped with the next font
 of the chain that has them; each glyph names its font. The array is allocated from `allocator`.
*>
fn Glyph[] Font.shape(&self, String s, float size, Allocator allocator) {
	return alloc::clone_slice(allocator, cached_shape(self, s, size));
}

// The glyphs of `s` at `size`, shaped on first use; they live until the cache starts over.
fn Glyph[] cached_shape(Font* self, String s, float size) @private {
	char[256] small;
	char[] key = s.len + 4 <= small.len ? small[:s.len + 4] : alloc::new_array(mem, char, s.len + 4);
	defer if (key.ptr != &small) free(key.ptr);
	mem::copy(key.ptr, &size, 4);
	mem::copy(key.ptr + 4, s.ptr, s.len);
	if (try found = self.shaped.get((String)key)) return found;

	if (self.shaped.len() >= SHAPE_CACHE_LIMIT) forget_shapes(self);
	self.shapes++;
	List{Glyph} glyphs;
	glyphs.init(self.allocator);
	if (s.contains_char('\t')) {
		@pool() {
			// a tab shapes as a space, whose glyph every font has and draws as nothing, and then widens
			String spaced = s.treplace("\t", " ");
			shape_into(self, &glyphs, spaced, 0, size, self);
			set_tab_stops(self, glyphs.array_view(), s, size);
		};
	} else {
		shape_into(self, &glyphs, s, 0, size, self);
	}
	Glyph[] owned = glyphs.array_view();
	self.shaped.set((String)key, owned);
	return owned;
}

// Widen the glyph of each tab in `s` to the next tab stop, every `tab_stop` spaces from the start of `s` or from its
// last newline.
fn void set_tab_stops(Font* self, Glyph[] glyphs, String s, float size) @private {
	float stop = self.width(" ", size) * (self.tab_stop ?: TAB_STOP);
	if (stop <= 0) return;
	float pen = 0;
	sz tab = -1;
	foreach (&g : glyphs) {
		bool marked = s[g.cluster] == '\t' && g.cluster == tab; // a mark after the tab, shaped into its cluster
		tab = g.cluster;
		switch (marked ? 0 : s[g.cluster]) {
			case '\t':
				g.advance = (math::floor(pen / stop + 0.001f) + 1) * stop - pen;
				pen += g.advance;
			case '\n':
				pen = 0;
			default:
				pen += g.advance;
		}
	}
}

fn void forget_shapes(Font* self) @private {
	self.shaped.@each(; String key, Glyph[] glyphs) {
		if (glyphs.ptr) alloc::free(self.allocator, glyphs.ptr);
	};
	self.shaped.clear();
}

fn void shape_into(Font* self, List{Glyph}* out, String s, uint base, float size, Font* first) @private {
	List{Shaped} shaped;
	// not the temp allocator: `out` may grow there, and a pool here would free its growth
	shaped.init(self.allocator);
	defer shaped.free();
	self.face.shape(s, size, &shaped);
	Shaped[] infos = shaped.array_view();
	uint count = (uint)infos.len;
	float k = size / self.units_per_em;
	for (uint i = 0; i < count;) {
		uint run = i;
		while (run < count && infos[run].id == 0) run++;
		if (run > i) {
			uint[2] span = missing_span(infos, i, run, (uint)s.len);
			// glyphs of runs that bidi put side by side may be apart in the text, around ones this font has
			while (run > i + 1 && holds_present(infos, span)) span = missing_span(infos, i, --run, (uint)s.len);
			uint start = span[0];
			uint end = span[1];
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
				infos[i].id,
				base + infos[i].cluster,
				infos[i].advance * k,
				infos[i].x_offset * k,
				infos[i].y_offset * k,
				self
			}
		);
		i++;
	}
}

// The bytes of the missing glyphs [i, run): from their lowest cluster to the next cluster after their highest, in
// either direction.
fn uint[2] missing_span(Shaped[] infos, uint i, uint run, uint len) @private {
	uint start = uint::max;
	uint high = 0;
	for (uint j = i; j < run; j++) {
		start = min(start, infos[j].cluster);
		high = max(high, infos[j].cluster);
	}
	uint end = len;
	foreach (g : infos) if (g.cluster > high) end = min(end, g.cluster);
	return { start, end };
}

// Whether a glyph the font has lies in the bytes of `span`.
fn bool holds_present(Shaped[] infos, uint[2] span) @private {
	foreach (g : infos) if (g.id && g.cluster >= span[0] && g.cluster < span[1]) return true;
	return false;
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
	char[] pixels; // one coverage byte a pixel, or RGBA with straight alpha when `color`
	uint width, height;
	int left, top;
	bool color;
}

<*
 Rasterize glyph `id` at `size` pixels into pixels allocated from `allocator`, with the outline the face has at
 `optical` pixels (0: `size`): on a dense display text is set at its logical size and drawn at more pixels, and faces
 with optical sizes must keep the shapes of the logical size. Faces that rasterize themselves (FreeType) ignore
 `optical`. Glyphs without an outline, such as spaces, give an empty bitmap with no pixels.
*>
fn Bitmap Font.rasterize(&self, uint id, float size, Allocator allocator, float optical = 0) {
	if (&self.face.render) return self.face.render(id, size, allocator);
	if (optical <= 0) optical = size;
	GlyphBox e = self.face.glyph_box(id, optical);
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
		self.face.draw(id, optical, &d);
		d.raster.fill(b.pixels);
	};
	return b;
}

<*
 Glyph `id` at `size` pixels in color, RGBA with straight alpha, when the font has color glyphs and this one has a
 color form; otherwise an empty bitmap, and the glyph is drawn from `rasterize` in the text color.
*>
fn Bitmap Font.rasterize_color(&self, uint id, float size, Allocator allocator) {
	if (!self.color || !&self.face.render_color) return { };
	return self.face.render_color(id, size, allocator);
}

<* Release the pixels, with the allocator given to `Font.rasterize`. *>
fn void Bitmap.free(&self, Allocator allocator) => alloc::free(allocator, self.pixels.ptr);
