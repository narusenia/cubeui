module cubeui;
import std::collections::list, std::math, flex;

<* One instance for the backend's quad shader; the layout matches its vertex attributes. *>
struct Quad {
	float[4] bounds; // x, y, width, height in logical pixels
	float[4] background; // straight alpha, 0..1
	float[4] border_color;
	float[4] params; // corner radius, border width, shadow blur (0 = not a shadow), 1 = glyph, 2 = image
	float[4] uv; // glyphs and images: x, y, width, height in their atlas, in pixels, so the atlas may grow
	float[4] clip; // x, y, width, height in logical pixels that the quad is cut to; width 0 = no clip
}

<*
 Quads for the laid-out tree under `root`, back to front: each element's shadow, the element, its image, then its text.
 `hovered` is the topmost element under the pointer; it and its ancestors use their hover colors.
 Text is drawn only with `fonts`, at `scale` physical pixels per logical pixel. Quads are cut to `clip`
 (x, y, width, height; width 0 = none), and the children of scroll regions to the region as well.
*>
fn void draw_list(
	Element* root,
	List{Quad}* out,
	Element* hovered = null,
	Fonts* fonts = null,
	float scale = 1,
	float[4] clip = { }
) {
	Style style = root.style;
	if (hovered && root.contains(hovered)) {
		if (style.hover.bg.a) style.bg = style.hover.bg;
		if (style.hover.border_color.a) style.border_color = style.hover.border_color;
	}

	Style* s = &style;
	flex::Rect rect = root.rect;
	if (s.shadow.color.a) {
		push_clipped(
			out,
			{
				.bounds = { rect.x + s.shadow.x, rect.y + s.shadow.y, rect.w, rect.h },
				.background = to_float(s.shadow.color),
				.params = { s.rounded, 0, s.shadow.blur > 0 ? s.shadow.blur : 0.5f, 0 },
			},
			clip
		);
	}
	if (s.bg.a || (s.border && s.border_color.a)) {
		push_clipped(
			out,
			{
				.bounds = { rect.x, rect.y, rect.w, rect.h },
				.background = to_float(s.bg),
				.border_color = to_float(s.border_color),
				.params = { s.rounded, s.border, 0, 0 },
			},
			clip
		);
	}

	if (root.image.width) push_image(root, out, clip);
	if (root.text.len && fonts && fonts.loaded) push_text(root, out, fonts, scale, clip);

	float[4] child_clip = clip;
	if (s.scroll) {
		child_clip = intersect(clip, { rect.x, rect.y, rect.w, rect.h });
		if (child_clip[2] <= 0 || child_clip[3] <= 0) return;
	}
	for (Element* c = root.first_child; c; c = c.next) draw_list(c, out, hovered, fonts, scale, child_clip);
	if (s.scroll) push_scroll_bars(root, out, child_clip);
}

<* Default width of a scroll bar thumb, in logical pixels. *>
const float SCROLL_BAR_WIDTH = 6;
<* Gap between a thumb and the region's edge, in logical pixels. *>
const float SCROLL_BAR_GAP = 2;
<* Default thumb color: mid gray, half transparent, so it shows on light and dark backgrounds. *>
const Color SCROLL_BAR_COLOR = { 128, 128, 128, 140 };

<* The thumbs of a scroll region; a width of 0 means the content fits that way and there is none. *>
struct Thumbs {
	flex::Rect vertical;
	flex::Rect horizontal;
}

<*
 Thumbs along the right and bottom edges of scroll region `e`, after layout; their length is the visible part of
 the content and their place the scroll position.
 @require e.style.scroll != null
*>
fn Thumbs scroll_thumbs(Element* e) {
	Scroll* scroll = e.style.scroll;
	flex::Rect rect = e.rect;
	float width = e.style.scroll_bar.width ?: SCROLL_BAR_WIDTH;
	float edge = width + SCROLL_BAR_GAP;
	Thumbs thumbs;
	if (scroll.max_y > 0) {
		float track = rect.h - 2 * SCROLL_BAR_GAP - (scroll.max_x > 0 ? edge : 0);
		float length = math::max(width * 2, track * rect.h / (rect.h + scroll.max_y));
		float y = rect.y + SCROLL_BAR_GAP + (track - length) * scroll.y / scroll.max_y;
		thumbs.vertical = { rect.x + rect.w - edge, y, width, length };
	}
	if (scroll.max_x > 0) {
		float track = rect.w - 2 * SCROLL_BAR_GAP - (scroll.max_y > 0 ? edge : 0);
		float length = math::max(width * 2, track * rect.w / (rect.w + scroll.max_x));
		float x = rect.x + SCROLL_BAR_GAP + (track - length) * scroll.x / scroll.max_x;
		thumbs.horizontal = { x, rect.y + rect.h - edge, length, width };
	}
	return thumbs;
}

fn void push_scroll_bars(Element* e, List{Quad}* out, float[4] clip) @private {
	Thumbs thumbs = scroll_thumbs(e);
	Color color = e.style.scroll_bar.color.a ? e.style.scroll_bar.color : SCROLL_BAR_COLOR;
	foreach (r : (flex::Rect[]) { thumbs.vertical, thumbs.horizontal }) {
		if (!r.w) continue;
		float radius = math::min(r.w, r.h) / 2;
		push_clipped(
			out,
			{ .bounds = { r.x, r.y, r.w, r.h }, .background = to_float(color), .params = { radius, 0, 0, 0 } },
			clip
		);
	}
}

// Push `quad` cut to `clip`, or nothing when it lies outside.
fn void push_clipped(List{Quad}* out, Quad quad, float[4] clip) @private {
	if (clip[2] > 0) {
		float reach = quad.params[2]; // shadows reach `blur` beyond their bounds
		float[4] b = quad.bounds;
		if (b[0] - reach >= clip[0] + clip[2] || b[0] + b[2] + reach <= clip[0]) return;
		if (b[1] - reach >= clip[1] + clip[3] || b[1] + b[3] + reach <= clip[1]) return;
		quad.clip = clip;
	}
	out.push(quad);
}

// The overlap of two x, y, width, height rects; a width of 0 in `a` means no clip, so `b` is returned.
fn float[4] intersect(float[4] a, float[4] b) @private {
	if (a[2] <= 0) return b;
	float x = math::max(a[0], b[0]);
	float y = math::max(a[1], b[1]);
	float right = math::min(a[0] + a[2], b[0] + b[2]);
	float bottom = math::min(a[1] + a[3], b[1] + b[3]);
	return { x, y, math::max(0f, right - x), math::max(0f, bottom - y) };
}

<* `c` as straight-alpha floats in 0..1, the form quads take. *>
fn float[4] to_float(Color c) => { c.r / 255f, c.g / 255f, c.b / 255f, c.a / 255f };
