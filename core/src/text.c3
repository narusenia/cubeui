// Text elements: the app's font and glyph atlas, measuring for layout, and glyph quads for drawing.
module cubeui;
import text, flex, cubeui::logging, std::math, std::collections::list;

<* Font size of text whose style sets none, in logical pixels. *>
const float DEFAULT_FONT_SIZE = 16;

<* Color of text whose style sets none. *>
const Color DEFAULT_TEXT_COLOR = { 0x1f, 0x23, 0x28, 255 };

<* The font text is set in, and the atlas its glyphs are drawn from. *>
struct Fonts {
	text::Font font;
	text::Atlas atlas;
	bool loaded;
	float size; // of text whose style and ancestors set none: the theme's font_size
	Color color; // likewise: the theme's text color
}

<*
 Set text in the font file at `path`. Characters it lacks come from the fallback fonts, then from an installed font
 that has them (see `set_system_fallback`).
*>
fn void? App.load_font(&self, String path) {
	if (self.fonts.loaded) self.free_font();
	self.fonts.font.load(self.allocator, path)!;
	self.fonts.loaded = true;
}

<*
 Set text in the installed font named `name`: a family ("Hiragino Sans"), a full name or a PostScript name, case
 ignored. NOT_FOUND when no installed font has that name; only macOS looks installed fonts up for now.
*>
fn void? App.load_system_font(&self, String name) {
	if (self.fonts.loaded) self.free_font();
	self.fonts.font.load_system(self.allocator, name)!;
	self.fonts.loaded = true;
}

// Without a loaded font, `run` sets text in the font the system shows its own interface in.
fn void load_default_font(App* self) @private {
	if (self.fonts.loaded) return;
	if (catch err = self.fonts.font.load_system_ui(self.allocator)) {
		logging::warn("no font loaded and no system interface font found (%s); text is not drawn", err);
		return;
	}
	self.fonts.loaded = true;
}

<*
 Draw characters the font lacks with the font file at `path`, tried after the fallbacks added before it.
 @require self.fonts.loaded : "load a font first"
*>
fn void? App.add_fallback_font(&self, String path) => (void)self.fonts.font.add_fallback(path)!;

<*
 Draw characters the font lacks with the installed font named `name` (as in `load_system_font`), tried after the
 fallbacks added before it.
 @require self.fonts.loaded : "load a font first"
*>
fn void? App.add_system_fallback_font(&self, String name) => (void)self.fonts.font.add_system_fallback(name)!;

<*
 Whether a character that no loaded font has is drawn with an installed font that has it, found through the OS
 and added to the fallbacks; on by default.
 @require self.fonts.loaded : "load a font first"
*>
fn void App.set_system_fallback(&self, bool on) => self.fonts.font.set_system_fallback(on);

<* Free the loaded font and empty the atlas of its glyphs and the icons; does nothing when no font is loaded. *>
fn void App.free_font(&self) {
	if (!self.fonts.loaded) return;
	self.fonts.font.free();
	self.fonts.atlas.free();
	self.fonts.atlas.init(self.allocator); // the next font numbers its glyphs as this one did
	self.fonts.loaded = false;
}

<* The font size of this text: its own, else the nearest ancestor's, else `fallback`; logical pixels. *>
fn float Element.text_size(&self, float fallback = DEFAULT_FONT_SIZE) {
	for (Element* e = self; e; e = e.parent) if (e.style.font_size > 0) return e.style.font_size;
	return fallback;
}

<* The color of this text: its own, else the nearest ancestor's, else `fallback`. *>
fn Color Element.text_color(&self, Color fallback = DEFAULT_TEXT_COLOR) {
	for (Element* e = self; e; e = e.parent) {
		Color color = e.looked ? e.look.color : e.style.color;
		if (color.a) return color;
	}
	return fallback;
}

// The theme's text size and color, for text that sets none.
fn float default_size(Fonts* fonts) @private => fonts && fonts.size > 0 ? fonts.size : DEFAULT_FONT_SIZE;
fn Color default_color(Fonts* fonts) @private => fonts && fonts.color.a ? fonts.color : DEFAULT_TEXT_COLOR;

<*
 Distance between the baselines of two lines of this text at `size`: `size` times its own or the nearest ancestor's
 `line_height`, else what `font` asks for.
*>
fn float Element.line_spacing(&self, text::Font* font, float size) {
	for (Element* e = self; e; e = e.parent) if (e.style.line_height > 0) return size * e.style.line_height;
	return line_height(font, size);
}

<* Distance between the baselines of two lines of `font` at `size`, in the unit of `size`. *>
fn float line_height(
	text::Font* font,
	float size
) => font.metrics(size).ascender - font.metrics(size).descender + font.metrics(size).line_gap;

struct TextLeaf @private {
	text::Font* font;
	String text;
	float size;
	float line_spacing;
	bool nowrap;
	bool ellipsis;
}

fn flex::Size measure_text(void* data, float max_width) @private {
	TextLeaf* leaf = data;
	// unrounded: a line that never wraps can take its exact width
	float full = leaf.font.width(leaf.text, leaf.size);
	if (leaf.ellipsis) return { math::min(full, math::max(max_width, 0f)), leaf.line_spacing }; // also with nowrap
	if (leaf.nowrap) return { full, leaf.line_spacing };
	float width = 0;
	sz count;

	@pool() {
		text::Line[] lines = leaf.font.wrap(leaf.text, leaf.size, max_width, tmem);
		foreach (line : lines) width = math::max(width, line.width);
		count = lines.len;
	};
	return { math::ceil(width), count * leaf.line_spacing };
}

<*
 Glyph quads of a text element, wrapped to its laid-out width. Glyphs are rasterized at the
 physical size (`scale` pixels per logical pixel) and snapped to physical pixels so they stay sharp.
 Lines outside `clip` are skipped.
*>
fn void push_text(Element* e, List{Quad}* out, Fonts* fonts, float scale, Clip clip) @private {
	text::Font* font = &fonts.font;
	float size = e.text_size(default_size(fonts));
	float[4] color = to_float(e.text_color(default_color(fonts)));
	text::Metrics metrics = font.metrics(size);
	float line_spacing = e.line_spacing(font, size);
	// extra spacing is split above and below the line, as in CSS
	float half_leading = (line_spacing - (metrics.ascender - metrics.descender + metrics.line_gap)) / 2;

	@pool() {
		String s = e.style.ellipsis ? cut_to_width(font, e.text, size, e.rect.w) : e.text;
		text::Line[] lines = e.style.nowrap || e.style.ellipsis ? { { 0, s.len, 0 } }
			: font.wrap(s, size, e.rect.w, tmem);
		foreach (i, line : lines) {
			float top = e.rect.y + i * line_spacing;
			if (clip.rect[2] > 0
				&& (top >= clip.rect[1] + clip.rect[3] || top + line_spacing <= clip.rect[1])) continue;
			float baseline = top + half_leading + metrics.ascender;
			push_line(out, fonts, s[line.start:line.end - line.start], e.rect.x, baseline, size, color, scale, clip);
		}
	};
}

<*
 Glyph quads of one line of `s` from `x` on `baseline` (logical pixels) at `size`, snapped to physical pixels.
 Shapes in the temp allocator, so call it inside a `@pool`.
*>
fn void push_line(
	List{Quad}* out,
	Fonts* fonts,
	String s,
	float x,
	float baseline,
	float size,
	float[4] color,
	float scale,
	Clip clip
) @private {
	float base = math::round(baseline * scale);
	float pen = x * scale;
	foreach (shaped : fonts.font.shape(s, size, tmem)) {
		text::AtlasGlyph? glyph = fonts.atlas.get(shaped.font, shaped.id, size * scale, size);
		if (catch glyph) break; // shortcut: an atlas at its largest drops the rest of the line, until glyphs are evicted
		if (glyph.width) {
			float gx = math::round(pen + shaped.x_offset * scale) + glyph.left;
			float gy = math::round(base - shaped.y_offset * scale) - glyph.top;
			push_clipped(
				out,
				{
					.bounds = { gx / scale, gy / scale, glyph.width / scale, glyph.height / scale },
					.background = color,
					.params = { 0, 0, 0, 1 },
					.uv = { glyph.x, glyph.y, glyph.width, glyph.height },
				},
				clip
			);
		}
		pen += shaped.advance * scale;
	}
}

const String ELLIPSIS = "…";

<*
 `s` as it fits in `width` at `size`: whole when it fits, else its longest start that leaves room for "…", with "…"
 after it. A cut string comes from the temp allocator.
*>
fn String cut_to_width(text::Font* font, String s, float size, float width) @private {
	if (font.width(s, size) <= width + 0.01f) return s;
	float room = width - font.width(ELLIPSIS, size);
	if (room < 0) return ""; // not even the ellipsis fits
	float[] prefix = font.prefix_widths(s, size);
	sz end = 0;
	for (sz at = 0; at < s.len; at++) {
		if ((s[at] & 0xC0) == 0x80) continue; // inside a character
		if (prefix[at] > room) break;
		end = at;
	}
	return s[:end].trim_right(" ").tconcat(ELLIPSIS);
}
