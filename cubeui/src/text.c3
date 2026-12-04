// Text elements: the app's font and glyph atlas, measuring for layout, and glyph quads for drawing.
module cubeui;
import text, flex, std::math, std::collections::list;

<* Font size of text whose style sets none, in logical pixels. *>
const float DEFAULT_FONT_SIZE = 16;

<* Color of text whose style sets none. *>
const Color DEFAULT_TEXT_COLOR = { 0x1f, 0x23, 0x28, 255 };

<* The font text is set in, and the atlas its glyphs are drawn from. *>
struct Fonts {
	text::Font font;
	text::Atlas atlas;
	bool loaded;
}

<* Set text in the font file at `path`. *>
fn void? App.load_font(&self, String path) {
	if (self.fonts.loaded) self.free_font();
	self.fonts.font.load(self.allocator, path)!;
	self.fonts.atlas.init(self.allocator);
	self.fonts.loaded = true;
}

<* Free the loaded font and its atlas; does nothing when no font is loaded. *>
fn void App.free_font(&self) {
	if (!self.fonts.loaded) return;
	self.fonts.font.free(self.allocator);
	self.fonts.atlas.free();
	self.fonts.loaded = false;
}

<* The font size of text in this style, in logical pixels. *>
fn float Style.text_size(&self) => self.font_size > 0 ? self.font_size : DEFAULT_FONT_SIZE;

<* The color of text in this style. *>
fn Color Style.text_color(&self) => self.color.a ? self.color : DEFAULT_TEXT_COLOR;

<* Distance between the baselines of two lines of `font` at `size`, in the unit of `size`. *>
fn float line_height(
	text::Font* font,
	float size
) => font.metrics(size).ascender - font.metrics(size).descender + font.metrics(size).line_gap;

struct TextLeaf @private {
	text::Font* font;
	String text;
	float size;
}

fn flex::Size measure_text(void* data, float max_width) @private {
	TextLeaf* leaf = data;
	float width = 0;
	sz count;

	@pool() {
		text::Line[] lines = leaf.font.wrap(leaf.text, leaf.size, max_width, tmem);
		foreach (line : lines) width = math::max(width, line.width);
		count = lines.len;
	};
	return { math::ceil(width), count * line_height(leaf.font, leaf.size) };
}

<*
 Glyph quads of a text element, wrapped to its laid-out width. Glyphs are rasterized at the
 physical size (`scale` pixels per logical pixel) and snapped to physical pixels so they stay sharp.
 Lines outside `clip` are skipped.
*>
fn void push_text(Element* e, List{Quad}* out, Fonts* fonts, float scale, float[4] clip) @private {
	text::Font* font = &fonts.font;
	float size = e.style.text_size();
	float[4] color = to_float(e.style.text_color());
	text::Metrics metrics = font.metrics(size);
	float line_spacing = metrics.ascender - metrics.descender + metrics.line_gap;
	float atlas_w = fonts.atlas.width;
	float atlas_h = fonts.atlas.height;

	@pool() {
		foreach (i, line : font.wrap(e.text, size, e.rect.w, tmem)) {
			float top = e.rect.y + i * line_spacing;
			if (clip[2] > 0 && (top >= clip[1] + clip[3] || top + line_spacing <= clip[1])) continue;
			float baseline = math::round((top + metrics.ascender) * scale);
			float pen = e.rect.x * scale;
			foreach (shaped : font.shape(e.text[line.start:line.end - line.start], size, tmem)) {
				text::AtlasGlyph? glyph = fonts.atlas.get(font, shaped.id, size * scale);
				if (catch glyph) break; // shortcut: a full atlas drops the rest of the line, until the atlas grows
				if (glyph.width) {
					float x = math::round(pen + shaped.x_offset * scale) + glyph.left;
					float y = math::round(baseline - shaped.y_offset * scale) - glyph.top;
					push_clipped(
						out,
						{
							.bounds = { x / scale, y / scale, glyph.width / scale, glyph.height / scale },
							.background = color,
							.params = { 0, 0, 0, 1 },
							.uv = {
								glyph.x / atlas_w,
								glyph.y / atlas_h,
								glyph.width / atlas_w,
								glyph.height / atlas_h
							},
						},
						clip
					);
				}
				pen += shaped.advance * scale;
			}
		}
	};
}
