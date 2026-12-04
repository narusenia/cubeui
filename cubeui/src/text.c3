// Text elements: the app's font and glyph atlas, measuring for layout, and glyph quads for drawing.
module cubeui;
import text, flex, std::math, std::collections::list;

const float DEFAULT_FONT_SIZE = 16;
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

fn void App.free_font(&self) {
	if (!self.fonts.loaded) return;
	self.fonts.font.free(self.allocator);
	self.fonts.atlas.free();
	self.fonts.loaded = false;
}

fn float Style.text_size(&self) => self.font_size > 0 ? self.font_size : DEFAULT_FONT_SIZE;
fn Color Style.text_color(&self) => self.color.a ? self.color : DEFAULT_TEXT_COLOR;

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
	TextLeaf* t = data;
	float width = 0;
	sz count;
	@pool() {
		text::Line[] lines = t.font.wrap(t.text, t.size, max_width, tmem);
		foreach (l : lines) width = math::max(width, l.width);
		count = lines.len;
	};
	return { math::ceil(width), count * line_height(t.font, t.size) };
}

<*
 Glyph quads of a text element, wrapped to its laid-out width. Glyphs are rasterized at the
 physical size (`scale` pixels per logical pixel) and snapped to physical pixels so they stay sharp.
*>
fn void push_text(Element* e, List{Quad}* out, Fonts* fonts, float scale) @private {
	text::Font* font = &fonts.font;
	float size = e.style.text_size();
	float[4] color = to_float(e.style.text_color());
	text::Metrics m = font.metrics(size);
	float lh = m.ascender - m.descender + m.line_gap;
	float atlas_w = fonts.atlas.width;
	float atlas_h = fonts.atlas.height;
	@pool() {
		foreach (i, l : font.wrap(e.text, size, e.rect.w, tmem)) {
			float baseline = math::round((e.rect.y + m.ascender + i * lh) * scale);
			float pen = e.rect.x * scale;
			foreach (g : font.shape(e.text[l.start:l.end - l.start], size, tmem)) {
				text::AtlasGlyph? a = fonts.atlas.get(font, g.id, size * scale);
				if (catch a) break; // shortcut: a full atlas drops the rest of the line, until the atlas grows
				if (a.width) {
					float x = math::round(pen + g.x_offset * scale) + a.left;
					float y = math::round(baseline - g.y_offset * scale) - a.top;
					out.push(
						{
							.bounds = { x / scale, y / scale, a.width / scale, a.height / scale },
							.background = color,
							.params = { 0, 0, 0, 1 },
							.uv = { a.x / atlas_w, a.y / atlas_h, a.width / atlas_w, a.height / atlas_h },
						}
					);
				}
				pen += g.advance * scale;
			}
		}
	};
}
