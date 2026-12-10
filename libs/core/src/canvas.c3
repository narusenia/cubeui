// Canvas elements: a method of the rendering entity draws paths, rectangles and text into the element after layout.
module qbui;
import std::collections::list, std::math, qbui::entity, text;

<*
 What a canvas method draws with, in logical pixels from the element's top-left corner. A path is built with
 `move_to`, `line_to`, `curve_to`, `arc`, `circle` and `close`, then filled or stroked; `begin_path` starts the next
 one. Everything is cut to the element. `theme` holds the App's theme for its colors.
*>
struct Canvas {
	float width; // the element's size
	float height;
	Path path;
	List{Quad}* out;
	Fonts* fonts;
	float scale; // physical pixels per logical pixel
	Clip clip;
	float[<2>] origin; // the element's top-left corner in the window
	Theme* theme; // the App's theme
}

<* Forget the current path, to build another. *>
fn void Canvas.begin_path(&self) => self.path.clear();

<* Start a new contour at (x, y). *>
fn void Canvas.move_to(&self, float x, float y) => self.path.move_to(x, y);

<* A straight line from the pen to (x, y); on an empty path, the start of its first contour. *>
fn void Canvas.line_to(&self, float x, float y) => self.path.line_to(x, y);

<* A quadratic Bezier from the pen to (x, y) with control point (cx, cy). *>
fn void Canvas.quad_to(&self, float cx, float cy, float x, float y) => self.path.quad_to(cx, cy, x, y);

<* A cubic Bezier from the pen to (x, y) with control points (c1x, c1y) and (c2x, c2y). *>
fn void Canvas.curve_to(&self, float c1x, float c1y, float c2x, float c2y, float x, float y) {
	self.path.curve_to(c1x, c1y, c2x, c2y, x, y);
}

<* A circular arc; see `Path.arc`. Angles are in radians and grow clockwise. *>
fn void Canvas.arc(&self, float cx, float cy, float r, float start, float end) => self.path.arc(cx, cy, r, start, end);

<* A closed circle around (cx, cy) of radius `r`, as a contour of its own. *>
fn void Canvas.circle(&self, float cx, float cy, float r) => self.path.circle(cx, cy, r);

<* Close the current contour with a line back to its start. *>
fn void Canvas.close(&self) => self.path.close();

<*
 Fill the current path in `color` by `rule`. Its edges are softened by a line half a physical pixel wide on each side.
*>
fn void Canvas.fill(&self, Color color, FillRule rule = NONZERO) {
	float[4] c = to_float(color);
	@pool() {
		Polyline line;
		line.init(tmem);
		self.path.flatten(&line, offset: self.origin, flatness: 0.2f / self.scale);
		List{float[<2>]} points;
		points.tinit();
		line.triangles(&points, rule);
		float[<2>][] t = points.array_view();
		for (sz i = 0; i + 2 < t.len; i += 3) {
			push_clipped(
				self.out,
				{
					.bounds = { t[i].x, t[i].y, t[i + 1].x, t[i + 1].y },
					.uv = { t[i + 2].x, t[i + 2].y, 0, 0 },
					.background = c,
					.params = { 0, 0, 0, 3 },
				},
				self.clip
			);
		}
		push_fill_edges(self, &line, rule, c);
	};
}

<* Stroke the current path in `color`, `width` logical pixels wide, with round joins and ends. *>
fn void Canvas.stroke(&self, Color color, float width = 1) {
	if (width <= 0) return;
	@pool() {
		Polyline line;
		line.init(tmem);
		self.path.flatten(&line, offset: self.origin, flatness: 0.2f / self.scale);
		// shortcut: each line is drawn on its own, so a translucent stroke is darker where lines meet
		push_segments(self, &line, width / 2, to_float(color));
	};
}

// A segment quad for each line of `line`.
fn void push_segments(Canvas* self, Polyline* line, float half_width, float[4] color) @private {
	foreach (run : line.runs) {
		float[<2>][] pts = line.run_points(run);
		if (pts.len < 2) continue;
		sz edges = run.closed ? pts.len : pts.len - 1;
		for (sz i = 0; i < edges; i++) push_segment(self, pts[i], pts[(i + 1) % pts.len], half_width, 0, color);
	}
}

fn void push_segment(Canvas* self, float[<2>] a, float[<2>] b, float half_width, float side, float[4] color) @private {
	push_clipped(
		self.out,
		{
			.bounds = { a.x, a.y, b.x, b.y },
			.uv = { half_width, side, 0, 0 },
			.background = color,
			.params = { 0, 0, 0, 4 },
		},
		self.clip
	);
}

// The soft edge of a fill: each edge between inside and outside is drawn on its outside only, fading over a
// physical pixel, so the fill's own pixels are not covered twice.
fn void push_fill_edges(Canvas* self, Polyline* line, FillRule rule, float[4] color) @private {
	float probe = 0.01f;
	foreach (run : line.runs) {
		float[<2>][] pts = line.run_points(run);
		if (pts.len < 3) continue;
		foreach (i, a : pts) {
			float[<2>] b = pts[(i + 1) % pts.len];
			float[<2>] d = b - a;
			float length = d.length();
			if (length == 0) continue;
			float[<2>] left = { -d.y / length * probe, d.x / length * probe };
			float[<2>] mid = (a + b) / 2;
			bool inside_left = inside(line.winding_at(mid + left), rule);
			bool inside_right = inside(line.winding_at(mid - left), rule);
			if (inside_left == inside_right) continue; // an edge inside the fill, or one with no area beside it
			push_segment(self, a, b, 0, inside_left ? -1 : 1, color);
		}
	}
}

<* A rectangle at (x, y), `w` x `h`, in `color`, with corners rounded by `radius`. *>
fn void Canvas.rect(&self, float x, float y, float w, float h, Color color, float radius = 0) {
	push_clipped(
		self.out,
		{
			.bounds = { self.origin.x + x, self.origin.y + y, w, h },
			.background = to_float(color),
			.params = { radius, 0, 0, 0 },
		},
		self.clip
	);
}

<* One line of `s` with its top-left corner at (x, y), in `color`, at `size` (0: the theme's body size). *>
fn void Canvas.text(&self, String s, float x, float y, Color color, float size = 0) {
	if (!self.fonts || !self.fonts.loaded) return;
	if (size <= 0) size = default_size(self.fonts);
	text::Metrics metrics = self.fonts.font.metrics(size);
	@pool() {
		push_line(
			self.out,
			self.fonts,
			&self.fonts.font,
			s,
			self.origin.x + x,
			self.origin.y + y + metrics.ascender,
			size,
			to_float(color),
			self.scale,
			self.clip
		);
	};
}

<* The width of `s` in one line at `size` (0: the theme's body size); 0 without a font. *>
fn float Canvas.text_width(&self, String s, float size = 0) {
	if (!self.fonts || !self.fonts.loaded) return 0;
	return self.fonts.font.width(s, size > 0 ? size : default_size(self.fonts));
}

<* Calls a canvas method: `entity` is the rendering entity's value, `method` the method and its argument. *>
alias CanvasFn = fn void(void* entity, Canvas* canvas, void* method);

<* A canvas method bound to the entity that rendered the element. *>
struct CanvasDraw @private {
	void* entity;
	CanvasFn call;
	void* method; // in the element arena
	Theme* theme;
}

<*
 A canvas element: after layout, `method` of the rendering entity draws into it with a `Canvas` its size, as
 `fn void Chart.draw(&self, Canvas* c)`, or with one argument, `fn void Chart.draw(&self, Canvas* c, Series s)`
 for `cx.canvas(style, &Chart.draw, series)`. A function of no entity takes the canvas first and one argument,
 `fn void draw_ring(Canvas* c, Ring ring)`, so components without state can draw too. Give it a size with `.w` and
 `.h` or `.grow`.
*>
macro void Cx.canvas(&self, Style style, method, ...) {
	self.open(style, $$FILE, $$LINE);
	self.parent.canvas = canvas_draw(self, method, ...$vaarg);
	self.close();
}

macro CanvasDraw* canvas_draw(Cx* cx, method, ...) @private {
	$if $Typeof(method)::params[0].type.inner == Canvas::typeid:
		return canvas_function(cx, method, ...$vaarg);
	$else
		return canvas_method(cx, method, ...$vaarg);
	$endif
}

// A function of no entity: `fn void draw_ring(Canvas* c, Ring ring)`.
macro CanvasDraw* canvas_function(Cx* cx, f, ...) @private {
	$assert $vaarg.len == 1 : "a canvas function takes the canvas and one argument";
	var $Arg = $Typefrom($Typeof(f)::params[1].type);
	canvas_fn::Bound{$Arg} bound = { f, $vaarg[0] };
	CanvasDraw d = { .call = &canvas_fn::call{$Arg}, .method = alloc::clone(cx.elements, bound), .theme = cx.theme() };
	return alloc::new(cx.elements, CanvasDraw, d);
}

// A method of the rendering entity, with or without one argument.
macro CanvasDraw* canvas_method(Cx* cx, method, ...) @private {
	var $Type = $Typefrom($Typeof(method)::params[0].type.inner); // the method's self
	entity::Slot* slot = &cx.app.entities.slots[cx.entity];
	assert(slot.value.type == $Type::typeid, "a canvas method of %s in the render of another type", $Type::name);
	$assert $vaarg.len <= 1 : "a canvas method takes at most one argument after the canvas";
	CanvasDraw d = { .entity = slot.value.ptr, .theme = cx.theme() };
	$if $vaarg.len == 0:
		canvas_method::Method{$Type} m = method;
		d.call = &canvas_method::call{$Type};
		d.method = alloc::clone(cx.elements, m);
	$else
		var $Arg = $Typefrom($Typeof(method)::params[2].type);
		canvas_method_with::Method{$Type, $Arg} m = method;
		d.call = &canvas_method_with::call{$Type, $Arg};
		d.method = alloc::clone(cx.elements, (canvas_method_with::Bound{$Type, $Arg}) { m, $vaarg[0] });
	$endif
	return alloc::new(cx.elements, CanvasDraw, d);
}

<* Run the canvas method of `e`, cut to `e` within `clip`. *>
fn void push_canvas(Element* e, List{Quad}* out, Fonts* fonts, float scale, Clip clip) @private {
	Clip inner = intersect(clip, e.rect, e.style.rounded);
	if (inner.rect[2] <= 0 || inner.rect[3] <= 0) return;
	@pool() {
		Canvas canvas = {
			.width = e.rect.w,
			.height = e.rect.h,
			.out = out,
			.fonts = fonts,
			.scale = scale,
			.clip = inner,
			.origin = { e.rect.x, e.rect.y },
			.theme = e.canvas.theme,
		};
		canvas.path.init(tmem);
		e.canvas.call(e.canvas.entity, &canvas, e.canvas.method);
	};
}

module qbui::canvas_method <Type>;
import qbui;

<* A canvas method of `Type`: `fn void Chart.draw(&self, Canvas* c)`. *>
alias Method = fn void(Type*, Canvas*);

<* The CanvasFn for a Method. *>
fn void call(void* entity, Canvas* canvas, void* method) => (*(Method*)method)((Type*)entity, canvas);

module qbui::canvas_method_with <Type, Arg>;
import qbui;

<* A canvas method of `Type` that takes an `Arg`: `fn void Chart.draw(&self, Canvas* c, Series s)`. *>
alias Method = fn void(Type*, Canvas*, Arg);

<* A canvas method and its argument. *>
struct Bound {
	Method method;
	Arg arg;
}

<* The CanvasFn for a Bound. *>
fn void call(void* entity, Canvas* canvas, void* bound) {
	Bound* b = bound;
	b.method((Type*)entity, canvas, b.arg);
}

module qbui::canvas_fn <Arg>;
import qbui;

<* A canvas function of no entity, with its argument: `fn void draw_ring(Canvas* c, Ring ring)`. *>
alias Fn = fn void(Canvas*, Arg);

<* A canvas function and its argument. *>
struct Bound {
	Fn f;
	Arg arg;
}

<* The CanvasFn for a Bound; there is no entity. *>
fn void call(void* entity, Canvas* canvas, void* bound) {
	Bound* b = bound;
	b.f(canvas, b.arg);
}
