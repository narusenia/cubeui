module qbui;
import std::collections::list, std::math, std::time, flex;

<* One instance for the backend's quad shader; the layout matches its vertex attributes. *>
struct Quad {
	float[4] bounds; // x, y, width, height in logical pixels
	float[4] background; // straight alpha, 0..1
	float[4] border_color;
	// corner radius, border width, shadow blur (0 = not a shadow), kind: 1 = glyph, 2 = image, 3 = triangle, 4 = segment,
	// 5 = custom shader (border width: its place in the shaders given to `Surface.draw`)
	float[4] params;
	// glyphs and images: x, y, width, height in their atlas, in pixels, so the atlas may grow
	// triangles: `bounds` holds the first two points and uv[0..1] the third
	// segments: `bounds` holds the ends, uv[0] half the width, uv[1] 1 or -1 to draw only left or right of a fill's edge
	// custom shaders: uv[0] the time in seconds, uv[1] the opacity; background and border_color are the shader's parameters
	float[4] uv;
	float[4] clip; // x, y, width, height in logical pixels that the quad is cut to; width 0 = no clip
	float[4] clip_radius; // corner radii of `clip`: top-left, top-right, bottom-right, bottom-left
	float[4] gradient; // GradientKind (0 = none), the angle in radians, the number of stops, the border's dash length
	float[8] stop_rgb; // each stop's color as r + g * 256 + b * 65536, which a float holds exactly
	float[8] stop_alpha; // 0..1
	float[8] stop_at;
	float[4] sides; // boxes: border widths of the top, right, bottom and left; all 0 = params[1] on each
	float[4] transform; // where the quad shows: p -> [m -n; n m] p + (x, y), as m, n, x, y; all 0 = where it is
}

// Pack `g` into the quad's gradient fields.
fn void put_gradient(Quad* q, Gradient* g) @private {
	q.gradient = { (float)g.kind.ordinal, g.angle * (float)math::PI / 180, (float)g.count, 0 };
	for (int i = 0; i < g.count; i++) {
		Color c = g.stops[i].color;
		q.stop_rgb[i] = (float)c.r + (float)c.g * 256 + (float)c.b * 65536;
		q.stop_alpha[i] = c.a / 255f;
		q.stop_at[i] = g.stops[i].at;
	}
}

<* The area quads are cut to: a rect with rounded corners. A rect width of 0 means no clip. *>
struct Clip @private {
	float[4] rect; // x, y, width, height in logical pixels
	float[4] radius; // top-left, top-right, bottom-right, bottom-left
	float fade; // 0 = opaque, 1 = invisible: how far quads inside fade out
	bool layer; // inside an effect's content, so a nested effect draws its children plainly
	float[4] transform; // the rotation and scale of the element and its ancestors, as `Quad.transform`; all 0 = none
}

<* Whether the style turns or scales its element. *>
fn bool Style.transforms(&self) => self.rotate != 0 || (self.scale != 0 && self.scale != 1);

// The style's rotation and scale around the center of `r`, as `Quad.transform`.
fn float[4] own_transform(flex::Rect r, Style* s) @private {
	float k = s.scale ?: 1;
	float a = s.rotate * (float)math::PI / 180;
	float m = k * math::cos(a);
	float n = k * math::sin(a);
	float ox = r.x + r.w / 2;
	float oy = r.y + r.h / 2;
	return { m, n, ox - (m * ox - n * oy), oy - (n * ox + m * oy) };
}

// `inner` and then `outer`, as one transform; all 0 is none.
fn float[4] compose(float[4] outer, float[4] inner) @private {
	if (outer == (float[4]) { }) return inner;
	float m = outer[0] * inner[0] - outer[1] * inner[1];
	float n = outer[1] * inner[0] + outer[0] * inner[1];
	float x = outer[0] * inner[2] - outer[1] * inner[3] + outer[2];
	float y = outer[1] * inner[2] + outer[0] * inner[3] + outer[3];
	return { m, n, x, y };
}

// Where the point `x`, `y` comes from before the element `e` turned and scaled it: the inverse of its own transform.
fn float[2] untransform(Element* e, float x, float y) @private {
	float[4] t = own_transform(e.rect, &e.style);
	float d = t[0] * t[0] + t[1] * t[1];
	if (d == 0) return { x, y };
	float px = x - t[2];
	float py = y - t[3];
	return { (t[0] * px + t[1] * py) / d, (t[0] * py - t[1] * px) / d };
}

<*
 Quads for the laid-out tree under `root`, back to front: each element's shadow, the element, its image, then its text.
 `hovered` is the topmost element under the pointer; it and its ancestors use their hover colors, and `pressed` and
 its ancestors their pressed colors (see `App.pressed_element`), `drop` its drop colors and `focused` its focus colors.
 Quads fade by
 the `fade` of their element and its ancestors.
 Text is drawn only with `fonts`, at `scale` physical pixels per logical pixel. Quads are cut to `clip`
 (no clip by default), and the children of scroll regions and of clipping elements to them, rounded corners included.
*>
fn void draw_list(
	Element* root,
	List{Quad}* out,
	Element* hovered = null,
	Fonts* fonts = null,
	float scale = 1,
	Clip clip = { },
	Element* pressed = null,
	Element* drop = null,
	Element* focused = null,
	List{ExternalTexture}* external_textures = null
) {
	Style style = root.style;
	if (root.looked) {
		style.bg = root.look.bg;
		style.border_color = root.look.border_color;
		style.fade = root.look.fade;
		style.bg_gradient = root.look.gradient;
	} else {
		Hover colors = root.state_colors(hovered, pressed, drop, focused);
		style.bg = colors.bg;
		style.border_color = colors.border_color;
	}

	Style* s = &style;
	flex::Rect rect = root.rect;
	if (s.fade > 0) clip.fade = 1 - (1 - clip.fade) * (1 - math::min(s.fade, 1f));
	if (clip.fade >= 1) return;
	if (s.transforms()) clip.transform = compose(clip.transform, own_transform(rect, s));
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
	float[4] sides = s.border_sides();
	bool bordered = (s.border || sides[0] || sides[1] || sides[2] || sides[3]) && s.border_color.a;
	bool within = s.border_at == INSIDE;
	bool uniform = sides[0] == sides[1] && sides[1] == sides[2] && sides[2] == sides[3];
	if (s.bg.a || s.bg_gradient.kind || (bordered && within)) {
		Quad q = {
			.bounds = { rect.x, rect.y, rect.w, rect.h },
			.background = to_float(s.bg),
			.border_color = to_float(s.border_color),
			.params = { s.rounded, within && uniform ? sides[0] : 0, 0, 0 },
			.sides = within && !uniform ? sides : { 0, 0, 0, 0 },
		};
		if (!within) q.border_color = { };
		if (s.bg_gradient.kind) put_gradient(&q, &s.bg_gradient);
		q.gradient[3] = s.dash;
		push_clipped(out, q, clip);
	}
	if (bordered && !within) {
		// a ring of its own around the box, so the background stays within the box under a see-through border
		float[4] room = s.border_room();
		float[4] reach = { sides[0] - room[0], sides[1] - room[1], sides[2] - room[2], sides[3] - room[3] };
		float widest = math::max(math::max(reach[0], reach[1]), math::max(reach[2], reach[3]));
		Quad q = {
			.bounds = {
				rect.x - reach[3],
				rect.y - reach[0],
				rect.w + reach[1] + reach[3],
				rect.h + reach[0] + reach[2]
			},
			.border_color = to_float(s.border_color),
			.params = { s.rounded > 0 ? s.rounded + widest : 0, uniform ? sides[0] : 0, 0, 0 },
			.sides = uniform ? { 0, 0, 0, 0 } : sides,
			.gradient = { 0, 0, 0, s.dash },
		};
		push_clipped(out, q, clip);
	}
	if (s.outline > 0 && s.outline_color.a) {
		float reach = s.outline_offset + s.outline;
		Quad q = {
			.bounds = { rect.x - reach, rect.y - reach, rect.w + reach * 2, rect.h + reach * 2 },
			.border_color = to_float(s.outline_color),
			.params = { s.rounded > 0 ? s.rounded + reach : 0, s.outline, 0, 0 },
			.gradient = { 0, 0, 0, s.dash },
		};
		push_clipped(out, q, clip);
	}

	if (root.image.width) push_image(root, out, clip);
	if (root.external_texture.handle) push_external_texture(root, out, clip, external_textures);
	bool layer = root.shader && root.shader.effect && !clip.layer && root.shader.shader.id && rect.w > 0 && rect.h > 0;
	if (root.shader && !root.shader.effect) push_shader(root, out, clip);
	if (root.text.len && fonts && fonts.loaded) push_text(root, out, fonts, scale, clip);
	if (root.canvas) push_canvas(root, out, fonts, scale, clip);
	if (root.icon && fonts) push_icon(root, out, fonts, scale, clip);

	Clip child_clip = clip;
	if (s.scroll || s.clip) {
		// inside the border, so children scrolled under it do not cover it
		float[4] b = s.border_room();
		flex::Rect inside = { rect.x + b[3], rect.y + b[0], rect.w - b[1] - b[3], rect.h - b[0] - b[2] };
		float widest = math::max(math::max(b[0], b[1]), math::max(b[2], b[3]));
		child_clip = intersect(clip, inside, math::max(s.rounded - widest, 0f));
		if (child_clip.rect[2] <= 0 || child_clip.rect[3] <= 0) return;
	}
	if (layer) {
		push_layer_start(root, out);
		child_clip.fade = 0; // the effect quad fades the whole content once
		child_clip.layer = true;
	}
	// siblings in order of `z`, those of one `z` in tree order
	bool layered = false;
	for (Element* c = root.first_child; c; c = c.next) layered = layered || c.style.z != 0;
	short low = 0;
	short high = 0;
	if (layered) for (Element* c = root.first_child; c; c = c.next) {
		low = math::min(low, c.style.z);
		high = math::max(high, c.style.z);
	}
	for (int z = low; z <= high; z = next_z(root, (short)z)) {
		for (Element* c = root.first_child; c; c = c.next) {
			if (!c.popup && c.style.z == z) draw_list(
				c,
				out,
				hovered,
				fonts,
				scale,
				child_clip,
				pressed,
				drop,
				focused,
				external_textures
			);
		}
	}
	if (s.scroll) push_scroll_bars(root, out, child_clip);
	if (layer) push_layer_end(root, out, clip);
	if (!root.parent) draw_popups(root, out, hovered, fonts, scale, pressed, drop, focused, clip.fade);
}

// The lowest `z` among the children of `e` above `z`, or past the highest when there is none.
fn int next_z(Element* e, short z) @private {
	int next = int::max;
	for (Element* c = e.first_child; c; c = c.next) if (c.style.z > z && c.style.z < next) next = c.style.z;
	return next;
}

<* Default width of a scroll bar thumb, in logical pixels. *>
const float SCROLL_BAR_WIDTH = 6;
<* Gap between a thumb and the region's edge, in logical pixels. *>
const float SCROLL_BAR_GAP = 2;
<* Default thumb color: mid gray, half transparent, so it shows on light and dark backgrounds. *>
const Color SCROLL_BAR_COLOR = { 128, 128, 128, 140 };

<* How long auto-hiding thumbs stay after the region last scrolled or the pointer left it. *>
const Duration SCROLL_BAR_REST = 800 * time::MS;
<* How long auto-hiding thumbs take to fade out after SCROLL_BAR_REST. *>
const Duration SCROLL_BAR_FADE = 300 * time::MS;

<* How much more opaque a thumb is under the pointer, out of 255. *>
const int SCROLL_BAR_HOVER = 80;

<* The thumbs of a scroll region; a width of 0 means the content fits that way and there is none. *>
struct Thumbs @private {
	flex::Rect vertical;
	flex::Rect horizontal;
}

<*
 Thumbs along the right and bottom edges of scroll region `e`, after layout; their length is the visible part of
 the content and their place the scroll position. None when its `scroll_bar.mode` is HIDDEN.
 @require e.style.scroll != null
*>
fn Thumbs scroll_thumbs(Element* e) {
	Scroll* scroll = e.style.scroll;
	flex::Rect rect = e.rect;
	float width = e.style.scroll_bar.width ?: SCROLL_BAR_WIDTH;
	float edge = width + SCROLL_BAR_GAP;
	Thumbs thumbs;
	if (e.style.scroll_bar.mode == HIDDEN) return thumbs;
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

fn void push_scroll_bars(Element* e, List{Quad}* out, Clip clip) @private {
	Thumbs thumbs = scroll_thumbs(e);
	Color color = e.style.scroll_bar.color.a ? e.style.scroll_bar.color : SCROLL_BAR_COLOR;
	float part = e.style.scroll_bar.mode == AUTO_HIDE ? e.style.scroll.shown : 1;
	if (part <= 0) return;
	foreach (i, r : (flex::Rect[]) { thumbs.vertical, thumbs.horizontal }) {
		if (!r.w) continue;
		Color shown = color;
		if (e.style.scroll.hover == i + 1) shown.a = (char)math::min(255, (int)color.a + SCROLL_BAR_HOVER);
		shown.a = (char)(shown.a * part);
		float radius = math::min(r.w, r.h) / 2;
		push_clipped(
			out,
			{ .bounds = { r.x, r.y, r.w, r.h }, .background = to_float(shown), .params = { radius, 0, 0, 0 } },
			clip
		);
	}
}

// Push `quad` cut to `clip`, or nothing when it lies outside.
fn void push_clipped(List{Quad}* out, Quad quad, Clip clip) @private {
	float[4] c = clip.rect;
	if (c[2] > 0) {
		float reach = quad.params[2]; // shadows reach `blur` beyond their bounds
		float[4] b = quad_box(&quad);
		if (b[0] - reach >= c[0] + c[2] || b[0] + b[2] + reach <= c[0]) return;
		if (b[1] - reach >= c[1] + c[3] || b[1] + b[3] + reach <= c[1]) return;
		quad.clip = c;
		quad.clip_radius = clip.radius;
	}
	quad.transform = clip.transform;
	if (quad.params[3] == 5) {
		quad.uv[1] *= 1 - clip.fade; // a custom shader's colors are its parameters, so it fades by itself
	} else {
		quad.background[3] *= 1 - clip.fade;
		quad.border_color[3] *= 1 - clip.fade;
		foreach (&a : quad.stop_alpha) *a *= 1 - clip.fade; // a gradient's colors
	}
	out.push(quad);
}

// The x, y, width and height that `quad` covers.
fn float[4] quad_box(Quad* quad) @private {
	float[4] b = quad.bounds;
	switch (quad.params[3]) {
		case 3:
			float x0 = math::min(b[0], b[2], quad.uv[0]);
			float y0 = math::min(b[1], b[3], quad.uv[1]);
			float x1 = math::max(b[0], b[2], quad.uv[0]);
			float y1 = math::max(b[1], b[3], quad.uv[1]);
			return { x0, y0, x1 - x0, y1 - y0 };
		case 4:
			float r = quad.uv[0] + 1;
			float x0 = math::min(b[0], b[2]) - r;
			float y0 = math::min(b[1], b[3]) - r;
			return { x0, y0, math::abs(b[2] - b[0]) + 2 * r, math::abs(b[3] - b[1]) + 2 * r };
		default:
			return b;
	}
}

// The overlap of `a` and `rect` with corner radius `radius`; an `a` of width 0 means no clip, so `rect` is returned.
// A corner of the overlap keeps the radius of the clip it comes from; when both have it, the larger one.
fn Clip intersect(Clip a, flex::Rect rect, float radius) @private {
	Clip b = { { rect.x, rect.y, rect.w, rect.h }, { radius, radius, radius, radius }, a.fade, a.layer, a.transform };
	if (a.rect[2] <= 0) return b;
	float x = math::max(a.rect[0], b.rect[0]);
	float y = math::max(a.rect[1], b.rect[1]);
	float right = math::min(a.rect[0] + a.rect[2], b.rect[0] + b.rect[2]);
	float bottom = math::min(a.rect[1] + a.rect[3], b.rect[1] + b.rect[3]);

	Clip out = { { x, y, math::max(0f, right - x), math::max(0f, bottom - y) }, { }, a.fade, a.layer, a.transform };
	float[2][4] corners = { { x, y }, { right, y }, { right, bottom }, { x, bottom } };
	foreach (i, corner : corners) {
		foreach (clip : (Clip[]) { a, b }) {
			if (corner == clip_corner(clip.rect, i)) out.radius[i] = math::max(out.radius[i], clip.radius[i]);
		}
	}
	return out;
}

// Corner `i` of an x, y, width, height rect: top-left, top-right, bottom-right, bottom-left.
fn float[2] clip_corner(float[4] r, sz i) @private {
	float[2][4] corners = {
		{ r[0], r[1] },
		{ r[0] + r[2], r[1] },
		{ r[0] + r[2], r[1] + r[3] },
		{ r[0], r[1] + r[3] }
	};
	return corners[i];
}

<* `c` as straight-alpha floats in 0..1, the form quads take. *>
fn float[4] to_float(Color c) => { c.r / 255f, c.g / 255f, c.b / 255f, c.a / 255f };
