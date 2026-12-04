module cubeui;
import std::collections::list, flex;

<* One instance for the backend's quad shader; the layout matches its vertex attributes. *>
struct Quad {
	float[4] bounds; // x, y, width, height in logical pixels
	float[4] background; // straight alpha, 0..1
	float[4] border_color;
	float[4] params; // corner radius, border width, shadow blur (0 = not a shadow), 1 = glyph
	float[4] uv; // glyphs: x, y, width, height in the atlas, 0..1
}

<*
 Quads for the laid-out tree under `root`, back to front: each element's shadow, the element, then its text.
 `hovered` is the topmost element under the pointer; it and its ancestors use their hover colors.
 Text is drawn only with `fonts`, at `scale` physical pixels per logical pixel.
*>
fn void draw_list(Element* root, List{Quad}* out, Element* hovered = null, Fonts* fonts = null, float scale = 1) {
	Style style = root.style;
	if (hovered && root.contains(hovered)) {
		if (style.hover.bg.a) style.bg = style.hover.bg;
		if (style.hover.border_color.a) style.border_color = style.hover.border_color;
	}

	Style* s = &style;
	flex::Rect rect = root.rect;
	if (s.shadow.color.a) {
		out.push(
			{
				.bounds = { rect.x + s.shadow.x, rect.y + s.shadow.y, rect.w, rect.h },
				.background = to_float(s.shadow.color),
				.params = { s.rounded, 0, s.shadow.blur > 0 ? s.shadow.blur : 0.5f, 0 },
			}
		);
	}
	if (s.bg.a || (s.border && s.border_color.a)) {
		out.push(
			{
				.bounds = { rect.x, rect.y, rect.w, rect.h },
				.background = to_float(s.bg),
				.border_color = to_float(s.border_color),
				.params = { s.rounded, s.border, 0, 0 },
			}
		);
	}

	if (root.text.len && fonts && fonts.loaded) push_text(root, out, fonts, scale);
	for (Element* c = root.first_child; c; c = c.next) draw_list(c, out, hovered, fonts, scale);
}

<* `c` as straight-alpha floats in 0..1, the form quads take. *>
fn float[4] to_float(Color c) => { c.r / 255f, c.g / 255f, c.b / 255f, c.a / 255f };
