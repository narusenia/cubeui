// Text elements: the app's font and glyph atlas, measuring for layout, and glyph quads for drawing.
module qbui;
import text, flex, qbui::logging, std::math, std::collections::list, std::collections::map;

<* Font size of text whose style sets none, in logical pixels. *>
const float DEFAULT_FONT_SIZE = 16;

<* Color of text whose style sets none. *>
const Color DEFAULT_TEXT_COLOR = { 0x1f, 0x23, 0x28, 255 };

<* Wrapped text, for mapping points to bytes and back: see `App.layout_text`. *>
alias TextLayout = text::Layout;

<* A rectangle in a `TextLayout`, in logical pixels from the text's top-left corner. *>
alias TextBox = text::TextBox;

<* An OpenType feature for a font's text; see `font_feature`. *>
alias FontFeature = text::FontFeature;

<*
 The OpenType feature `tag` set to `value`: `qbui::font_feature("liga", 0)` turns standard ligatures off,
 `qbui::font_feature("tnum")` makes digits one width.
 @require tag.len == 4 : "an OpenType tag has four letters"
*>
fn FontFeature font_feature(String tag, uint value = 1) => text::feature(tag, value);

<*
 `s` laid out as a text element with `style` lays it out in `width` logical pixels (`float::inf` for one line), for
 placing carets and selections and finding the byte under the pointer. Memory comes from `allocator`; free it with
 `free`. Needs a loaded font.
*>
fn TextLayout App.layout_text(&self, String s, float width, Style style = { }, Allocator allocator = tmem) {
	Element e = { .style = style };
	float size = e.text_size(default_size(&self.fonts));
	float max_width = style.nowrap || style.ellipsis ? float::inf : width;
	text::Font* font = self.fonts.get(style.font);
	return font.layout(s, size, max_width, e.line_spacing(font, size), allocator);
}

<* As `App.layout_text`, from a handler or render. *>
fn TextLayout Cx.layout_text(
	&self,
	String s,
	float width,
	Style style = { },
	Allocator allocator = tmem
) => self.app.layout_text(s, width, style, allocator);

<* The App's fonts, for measuring text. *>
fn Fonts* Cx.fonts(&self) => &self.app.fonts;

<*
 As `App.set_tab_stop`, from a handler, as when a setting changes while the app runs.
 @require spaces > 0
*>
fn void Cx.set_tab_stop(&self, FontId id, float spaces) => self.app.set_tab_stop(id, spaces);

<* As `App.add_system_font`, from a handler, as when a setting names another font while the app runs. *>
fn FontId? Cx.add_system_font(&self, String name, float weight = 400) => self.app.add_system_font(name, weight);

<*
 One of the app's fonts: 0 is the one `load_font` sets, the others come from `add_font` in the order they were added.
*>
alias FontId = ushort;

<* The fonts text is set in, and the atlas their glyphs are drawn from. *>
struct Fonts {
	text::Font font;
	List{text::Font*} more; // the fonts `add_font` added: FontId 1 and on
	text::Atlas atlas;
	Images* images; // where color glyphs, such as emoji, are kept; null keeps them out
	HashMap{ulong, ColorGlyph} colors; // color glyphs by font, glyph and size; an empty image for glyphs without color
	bool loaded;
	float size; // of text whose style and ancestors set none: the theme's font_size
	Color color; // likewise: the theme's text color
}

<* A color glyph in the image atlas, and where it sits from the pen, in physical pixels as in `text::Bitmap`. *>
struct ColorGlyph @private {
	Image image;
	int left, top;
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
 ignored. NOT_FOUND when no installed font has that name. Windows matches family names only.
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

<*
 OpenType features for the text in font `id` (0 for the loaded font) and its fallbacks, replacing those set before;
 past text::FONT_FEATURES (8) are ignored. A font file added twice can carry different features under two ids.
 @require self.fonts.loaded : "load a font first"
*>
fn void App.set_font_features(&self, FontId id, FontFeature[] features) => self.fonts.get(id).set_features(features);

<*
 Put tab stops `spaces` spaces apart in the text of font `id` (0 for the loaded font); text::TAB_STOP (4) until set.
 @require self.fonts.loaded : "load a font first"
 @require spaces > 0
*>
fn void App.set_tab_stop(&self, FontId id, float spaces) => self.fonts.get(id).set_tab_stop(spaces);

<* The font chain of `id`; the loaded font for 0 and for an id the app does not have. *>
fn text::Font* Fonts.get(&self, FontId id) => id > 0 && id <= self.more.len() ? self.more[(sz)id - 1] : &self.font;

<*
 Add the font file at `path` at `weight` (100 to 900, for variable fonts), for text whose style sets the returned id
 as its `font`, such as a monospace font for code or the bold weight of the loaded font. It falls back to installed
 fonts like the loaded font. Freed with the loaded font; without one, the system's interface font is loaded first.
*>
fn FontId? App.add_font(&self, String path, float weight = 400) {
	text::Font* f = alloc::new(self.allocator, text::Font);
	defer catch alloc::free(self.allocator, f);
	f.load(self.allocator, path)!;
	return keep_font(self, f, weight);
}

<* As `add_font`, with the installed font named `name` (as in `load_system_font`). *>
fn FontId? App.add_system_font(&self, String name, float weight = 400) {
	text::Font* f = alloc::new(self.allocator, text::Font);
	defer catch alloc::free(self.allocator, f);
	f.load_system(self.allocator, name)!;
	return keep_font(self, f, weight);
}

fn FontId keep_font(App* self, text::Font* f, float weight) @private {
	load_default_font(self);
	if (!self.fonts.more.allocator) self.fonts.more.init(self.allocator);
	f.set_weight(weight);
	f.set_chain((ushort)self.fonts.more.len() + 1);
	self.fonts.more.push(f);
	return (FontId)self.fonts.more.len();
}

<* Free the loaded font and the added ones, and empty the atlas of its glyphs and the icons. *>
fn void App.free_font(&self) {
	// added fonts are kept even when the first font failed to load
	foreach (f : self.fonts.more) {
		f.free();
		alloc::free(self.allocator, f);
	}
	if (self.fonts.more.allocator) self.fonts.more.free();
	if (!self.fonts.loaded) return;
	self.fonts.font.free();
	self.fonts.atlas.free();
	self.fonts.atlas.init(self.allocator); // the next font numbers its glyphs as this one did
	self.fonts.colors.clear(); // their images stay in the image atlas
	self.fonts.loaded = false;
}

<* The font size of this text: its own, else the nearest ancestor's, else `fallback`; logical pixels. *>
fn float Element.text_size(&self, float fallback = DEFAULT_FONT_SIZE) {
	for (Element* e = self; e; e = e.parent) if (e.style.font_size > 0) return e.style.font_size;
	return fallback;
}

<* The font of this text: its own, else the nearest ancestor's, else the loaded font (0). *>
fn FontId Element.text_font(&self) {
	for (Element* e = self; e; e = e.parent) if (e.style.font) return e.style.font;
	return 0;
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

<*
 How bytes [start, end) of a styled text are painted. Runs that set no `font` change only colors and lines, not the
 shaping, so they never move the text. Offsets keep to character boundaries.
*>
struct TextRun {
	sz start, end;
	Color color; // zero = the element's text color
	Color background; // zero = none; fills the line's height
	bool underline; // in the run's color
	bool wavy; // a wavy underline, as under errors
	Color underline_color; // zero = the run's color
	// from `app.add_font`, at the element's size and line spacing, such as a monospace font for code; 0 = the element's
	FontId font;
}

<* Whether `runs` are sorted by start and do not overlap, as styled text needs. *>
fn bool is_sorted(TextRun[] runs) {
	for (sz i = 1; i < runs.len; i++) if (runs[i].start < runs[i - 1].end) return false;
	return true;
}

<*
 Lay `overlay` over `runs`, which are sorted and do not overlap, and keep them so: runs that cross its edges are split,
 the parts under it take its non-zero fields (a color with alpha, `underline`, `wavy`) and keep the others, and the
 bytes no run covered get the overlay's own runs. Used to layer find matches or diagnostics over syntax colors.

 @param [&inout] runs : "sorted runs that do not overlap"
 @param overlay : "the run laid on top; an empty one changes nothing"
*>
fn void overlay_run(List{TextRun}* runs, TextRun overlay) {
	sz cursor = overlay.start;
	sz i = 0;
	while (i < runs.len() && cursor < overlay.end) {
		TextRun run = runs.get(i);
		if (run.end <= cursor) {
			i++;
			continue;
		}
		if (run.start >= overlay.end) break;
		if (cursor < run.start) {
			runs.insert_at(i++, overlay_part(overlay, cursor, run.start));
			cursor = run.start;
			continue;
		}
		if (run.start < cursor) {
			TextRun before = run;
			before.end = cursor;
			runs.get_ref(i).start = cursor;
			runs.insert_at(i++, before);
		}
		if (run.end > overlay.end) {
			TextRun after = run;
			after.start = overlay.end;
			runs.get_ref(i).end = overlay.end;
			runs.insert_at(i + 1, after);
		}
		TextRun* under = runs.get_ref(i);
		if (overlay.color.a) under.color = overlay.color;
		if (overlay.background.a) under.background = overlay.background;
		if (overlay.underline) under.underline = true;
		if (overlay.wavy) under.wavy = true;
		if (overlay.underline_color.a) under.underline_color = overlay.underline_color;
		if (overlay.font) under.font = overlay.font;
		cursor = under.end;
		i++;
	}
	if (cursor < overlay.end) runs.insert_at(i, overlay_part(overlay, cursor, overlay.end));
}

fn TextRun overlay_part(TextRun overlay, sz start, sz end) @private {
	overlay.start = start;
	overlay.end = end;
	return overlay;
}

struct TextLeaf @private {
	text::Font* font;
	String text;
	float size;
	float line_spacing;
	bool nowrap;
	bool ellipsis;
	ushort max_lines;
	Fonts* fonts;
	TextRun[] runs;
}

// The glyphs of `s`, bytes from `offset` of a styled text, each part shaped with the font of its run or with `font`,
// in the temp allocator.
fn text::Glyph[] shape_runs(Fonts* fonts, text::Font* font, String s, float size, TextRun[] runs, sz offset) @private {
	if (!has_fonts(runs)) return font.shape(s, size, tmem);
	List{text::Glyph} glyphs;
	glyphs.tinit();
	sz at = 0;
	foreach (run : runs) {
		sz a = math::clamp(run.start - offset, at, s.len);
		sz b = math::clamp(run.end - offset, a, s.len);
		if (!run.font || a == b) continue;
		push_shaped(&glyphs, font, s, at, a, size);
		push_shaped(&glyphs, fonts.get(run.font), s, a, b, size);
		at = b;
	}
	push_shaped(&glyphs, font, s, at, s.len, size);
	return glyphs.array_view();
}

// Shapes bytes [a, b) of `s` with `font` onto `glyphs`, their clusters counted in `s`.
fn void push_shaped(List{text::Glyph}* glyphs, text::Font* font, String s, sz a, sz b, float size) @private {
	if (a == b) return;
	foreach (g : font.shape(s[a:b - a], size, tmem)) {
		g.cluster += (uint)a;
		glyphs.push(g);
	}
}

fn bool has_fonts(TextRun[] runs) @private {
	foreach (run : runs) if (run.font) return true;
	return false;
}

// Running widths of `s` as `shape_runs` shapes it, as `Font.prefix_widths` makes them; in the temp allocator.
fn float[] run_prefix(Fonts* fonts, text::Font* font, String s, float size, TextRun[] runs, sz offset) @private {
	if (!has_fonts(runs)) return font.prefix_widths(s, size);
	float[] prefix = mem::temp_array(float, s.len + 1);
	foreach (g : shape_runs(fonts, font, s, size, runs, offset)) prefix[g.cluster + 1] += g.advance;
	for (sz i = 1; i <= s.len; i++) prefix[i] += prefix[i - 1];
	return prefix;
}

// `s` wrapped as `Font.wrap` does, with the widths the runs' fonts give it.
fn text::Line[] wrap_runs(
	Fonts* fonts,
	text::Font* font,
	String s,
	float size,
	float max_width,
	TextRun[] runs,
	Allocator allocator
) @private {
	if (!has_fonts(runs)) return font.wrap(s, size, max_width, allocator);
	return text::wrap_widths(s, run_prefix(fonts, font, s, size, runs, 0), max_width, allocator);
}

fn flex::Size measure_text(void* data, float max_width) @private {
	TextLeaf* leaf = data;
	// unrounded: a line that never wraps can take its exact width
	float full = leaf.font.width(leaf.text, leaf.size);
	if (has_fonts(leaf.runs)) {
		@pool() {
			full = run_prefix(leaf.fonts, leaf.font, leaf.text, leaf.size, leaf.runs, 0)[^1];
		};
	}
	if (leaf.ellipsis) return { math::min(full, math::max(max_width, 0f)), leaf.line_spacing }; // also with nowrap
	if (leaf.nowrap) return { full, leaf.line_spacing };
	float width = 0;
	sz count;

	@pool() {
		text::Line[] lines = wrap_runs(leaf.fonts, leaf.font, leaf.text, leaf.size, max_width, leaf.runs, tmem);
		foreach (line : lines) width = math::max(width, line.width);
		count = leaf.max_lines ? math::min(lines.len, (sz)leaf.max_lines) : lines.len;
		if (count < lines.len && max_width < float::inf) width = math::max(
			width,
			max_width
		); // the last line is cut to it
	};
	return { math::ceil(width), count * leaf.line_spacing };
}

<*
 Glyph quads of a text element, wrapped to its laid-out width. Glyphs are rasterized at the
 physical size (`scale` pixels per logical pixel) and snapped to physical pixels so they stay sharp.
 Lines outside `clip` are skipped.
*>
fn void push_text(Element* e, List{Quad}* out, Fonts* fonts, float scale, Clip clip) @private {
	text::Font* font = fonts.get(e.text_font());
	float size = e.text_size(default_size(fonts));
	float[4] color = to_float(e.text_color(default_color(fonts)));
	text::Metrics metrics = font.metrics(size);
	float line_spacing = e.line_spacing(font, size);
	// extra spacing is split above and below the line, as in CSS
	float half_leading = (line_spacing - (metrics.ascender - metrics.descender + metrics.line_gap)) / 2;
	// the text sits inside the padding, which the layout counted in its size
	flex::Edges pad = e.style.layout().padding;
	flex::Rect r = {
		e.rect.x + pad.left,
		e.rect.y + pad.top,
		math::max(e.rect.w - pad.left - pad.right, 0f),
		math::max(e.rect.h - pad.top - pad.bottom, 0f)
	};

	@pool() {
		// shortcut: the ellipsis cuts by the element's font, not the runs' fonts, until styled text needs ellipses
		String s = e.style.ellipsis ? cut_to_width(font, e.text, size, r.w) : e.text;
		text::Line[] lines = e.style.nowrap || e.style.ellipsis ? { { 0, s.len, 0 } }
			: wrap_runs(fonts, font, s, size, r.w, e.runs, tmem);
		String last_cut; // the last line of text cut at `max_lines`, with "…"
		if (e.style.max_lines && lines.len > e.style.max_lines) {
			lines = lines[:e.style.max_lines];
			String rest = s[lines[^1].start..];
			if (try newline = rest.index_of_char('\n')) rest = rest[:newline];
			last_cut = cut_to_width(font, rest, size, r.w, cut: true);
		}
		foreach (i, line : lines) {
			float top = r.y + i * line_spacing;
			if (clip.rect[2] > 0
				&& (top >= clip.rect[1] + clip.rect[3] || top + line_spacing <= clip.rect[1])) continue;
			float baseline = top + half_leading + metrics.ascender;
			String part = last_cut.ptr && i + 1 == lines.len ? last_cut : s[line.start:line.end - line.start];
			if (e.runs.len) push_run_backgrounds(
				out,
				fonts,
				font,
				part,
				e.runs,
				line.start,
				r.x,
				top,
				line_spacing,
				size,
				clip
			);
			push_line(out, fonts, font, part, r.x, baseline, size, color, scale, clip, e.runs, line.start);
			if (e.runs.len) push_underlines(
				out,
				fonts,
				font,
				part,
				e.runs,
				line.start,
				r.x,
				baseline,
				size,
				color,
				clip
			);
		}
	};
}

<*
 Glyph `id` of `font` at `px` physical pixels in color, put in the image atlas on first use; an empty image when it
 has no color form, there is no image atlas, or the atlas is full.
*>
fn ColorGlyph color_glyph(Fonts* fonts, text::Font* font, uint id, float px) @private {
	ulong key = ((ulong)font.chain << 8 | font.id) << 48 | (ulong)id << 32 | ((ulong)(px * 64) & 0xFFFFFFFF);
	if (try found = fonts.colors.get(key)) return found;
	ColorGlyph g;
	if (fonts.images) {
		@pool() {
			text::Bitmap b = font.rasterize_color(id, px, tmem);
			if (b.pixels.len) {
				if (try image = fonts.images.add(fonts.colors.allocator, b.pixels, b.width, b.height)) {
					g = { image, b.left, b.top };
				}
			}
		};
	}
	fonts.colors.set(key, g);
	return g;
}

<*
 Glyph quads of one line of `s` from `x` on `baseline` (logical pixels) at `size`, snapped to physical pixels.
 Shapes in the temp allocator, so call it inside a `@pool`.
*>
fn void push_line(
	List{Quad}* out,
	Fonts* fonts,
	text::Font* font,
	String s,
	float x,
	float baseline,
	float size,
	float[4] color,
	float scale,
	Clip clip,
	TextRun[] runs = { },
	sz offset = 0 // of `s` in the text the runs count bytes of
) @private {
	float base = math::round(baseline * scale);
	float pen = x * scale;
	foreach (shaped : shape_runs(fonts, font, s, size, runs, offset)) {
		float[4] paint = color;
		if (runs.len) {
			sz run = run_at(runs, offset + shaped.cluster);
			if (run >= 0 && runs[run].color.a) paint = to_float(runs[run].color);
		}
		if (shaped.font.color) {
			ColorGlyph colored = color_glyph(fonts, shaped.font, shaped.id, size * scale);
			if (colored.image.width) {
				float gx = math::round(pen + shaped.x_offset * scale) + colored.left;
				float gy = math::round(base - shaped.y_offset * scale) - colored.top;
				Image image = colored.image;
				push_clipped(
					out,
					{
						.bounds = { gx / scale, gy / scale, image.width / scale, image.height / scale },
						.background = { 1, 1, 1, paint[3] },
						.params = { 0, 0, 0, 2 },
						.uv = { image.x, image.y, image.width, image.height },
					},
					clip
				);
				pen += shaped.advance * scale;
				continue;
			}
		}
		text::AtlasGlyph? glyph = fonts.atlas.get(shaped.font, shaped.id, size * scale, size);
		if (catch glyph) break; // shortcut: an atlas at its largest drops the rest of the line, until glyphs are evicted
		if (glyph.width) {
			float gx = math::round(pen + shaped.x_offset * scale) + glyph.left;
			float gy = math::round(base - shaped.y_offset * scale) - glyph.top;
			push_clipped(
				out,
				{
					.bounds = { gx / scale, gy / scale, glyph.width / scale, glyph.height / scale },
					.background = paint,
					.params = { 0, 0, 0, 1 },
					.uv = { glyph.x, glyph.y, glyph.width, glyph.height },
				},
				clip
			);
		}
		pen += shaped.advance * scale;
	}
}

<* The run that holds byte `at`, or -1. *>
fn sz run_at(TextRun[] runs, sz at) @private {
	sz low = 0;
	sz high = runs.len;
	while (low < high) {
		sz mid = (low + high) / 2;
		if (runs[mid].end <= at) {
			low = mid + 1;
		} else {
			high = mid;
		}
	}
	return low < runs.len && runs[low].start <= at ? low : -1;
}

<* Calls the body with the left and right x, in logical pixels, of each run's part of the line `s` at `offset`. *>
macro @each_run_span(
	Fonts* fonts,
	text::Font* font,
	String s,
	TextRun[] runs,
	sz offset,
	float x,
	float size; @body(TextRun run, float left, float right)
) {
	float[] prefix = run_prefix(fonts, font, s, size, runs, offset);
	foreach (run : runs) {
		sz a = math::max(run.start - offset, (sz)0);
		sz b = math::min(run.end - offset, s.len);
		if (a < b) @body(run, x + prefix[a], x + prefix[b]);
	}
}

<* Backgrounds of the runs on one line, as high as the line. Shapes in the temp allocator. *>
fn void push_run_backgrounds(
	List{Quad}* out,
	Fonts* fonts,
	text::Font* font,
	String s,
	TextRun[] runs,
	sz offset,
	float x,
	float top,
	float height,
	float size,
	Clip clip
) @private {
	@each_run_span(fonts, font, s, runs, offset, x, size ; TextRun run, float left, float right) {
		if (run.background.a) {
			push_clipped(
				out,
				{ .bounds = { left, top, right - left, height }, .background = to_float(run.background) },
				clip
			);
		}
	};
}

<* Underlines of the runs on one line, straight or wavy, in each run's underline color. Shapes in the temp allocator. *>
fn void push_underlines(
	List{Quad}* out,
	Fonts* fonts,
	text::Font* font,
	String s,
	TextRun[] runs,
	sz offset,
	float x,
	float baseline,
	float size,
	float[4] color,
	Clip clip
) @private {
	text::Metrics m = font.metrics(size);
	float thickness = math::max(1f, m.underline_thickness);
	float y = baseline - m.underline_position;
	@each_run_span(fonts, font, s, runs, offset, x, size ; TextRun run, float left, float right) {
		float[4] paint = run.underline_color.a ? to_float(run.underline_color)
			: run.color.a ? to_float(run.color)
			: color;
		if (run.wavy) {
			// a sine drawn as short segments, a period every few pixels
			float amplitude = thickness;
			float period = 4 * thickness + 2;
			float step = period / 8;
			float[<2>] from = { left, y };
			for (float at = left + step; at < right + step; at += step) {
				float end = math::min(at, right);
				float[<2>] to = { end, y - amplitude * math::sin((end - left) * 2 * (float)math::PI / period) };
				push_clipped(
					out,
					{
						.bounds = { from.x, from.y, to.x, to.y },
						.uv = { thickness / 2, 0, 0, 0 },
						.background = paint,
						.params = { 0, 0, 0, 4 }
					},
					clip
				);
				from = to;
			}
		} else if (run.underline) {
			push_clipped(out, { .bounds = { left, y, right - left, thickness }, .background = paint }, clip);
		}
	};
}

const String ELLIPSIS = "…";

<*
 `s` as it fits in `width` at `size`: whole when it fits (unless `cut`, when more text follows it), else its longest
 start that leaves room for "…", with "…" after it. A cut string comes from the temp allocator.
*>
fn String cut_to_width(text::Font* font, String s, float size, float width, bool cut = false) @private {
	if (!cut && font.width(s, size) <= width + 0.01f) return s;
	float room = width - font.width(ELLIPSIS, size);
	if (room < 0) return ""; // not even the ellipsis fits
	float[] prefix = font.prefix_widths(s, size);
	sz end = 0;
	Char32 prev = 0;
	for (sz at = 0; at < s.len;) {
		sz n = s.len - at;
		Char32 c = conv::utf8_to_char32(&s[at], &n) ?? 0xFFFD;
		if (n < 1) n = 1;
		if (prefix[at] > room) break;
		if (!text::joins_previous(prev, c)) end = at;
		prev = c;
		at += n;
	}
	if (prefix[s.len] <= room) end = s.len; // all of it fits before the "…"
	return s[:end].trim_right(" ").tconcat(ELLIPSIS);
}
