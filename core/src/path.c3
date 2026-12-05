// Vector paths: lines, curves and arcs, flattened into polylines that icons rasterize into the atlas and canvases cut
// into triangles.
module cubeui;
import std::collections::list, std::math, std::sort, text;

<* Which parts of a path count as inside where its contours overlap or nest. *>
enum FillRule {
	NONZERO, // inside where the contours wind around a point a nonzero number of times
	EVEN_ODD, // inside where a ray from the point crosses the contours an odd number of times
}

<* What a path segment does. *>
enum SegmentKind {
	MOVE,
	LINE,
	QUAD, // quadratic Bezier: p[0] control, p[1] end
	CUBIC, // cubic Bezier: p[0] and p[1] controls, p[2] end
	CLOSE,
}

<* One step of a path; points past what the kind uses are unset. *>
struct Segment {
	SegmentKind kind;
	float[<2>][3] p;
}

<*
 Contours of lines, curves and arcs, in any units; `flatten` turns them into a polyline in pixels.
 `cubeui::Path p; p.init(mem); p.move_to(0, 0); p.line_to(10, 0); ... p.free();`
*>
struct Path {
	List{Segment} segments;
	float[<2>] start; // where the current contour began
	float[<2>] pen;
}

<* Start an empty path whose segments come from `allocator`; release it with `free`. *>
fn void Path.init(&self, Allocator allocator) {
	*self = { };
	self.segments.init(allocator);
}

<* Release the segments. *>
fn void Path.free(&self) => self.segments.free();

<* Remove every segment, keeping the memory. *>
fn void Path.clear(&self) {
	self.segments.clear();
	self.start = self.pen = { 0, 0 };
}

<* Start a new contour at (x, y). *>
fn void Path.move_to(&self, float x, float y) {
	self.segments.push({ .kind = MOVE, .p = { { x, y }, { }, { } } });
	self.start = self.pen = { x, y };
}

<* A straight line from the pen to (x, y); on an empty path, the start of its first contour. *>
fn void Path.line_to(&self, float x, float y) {
	if (!self.segments.len()) {
		self.move_to(x, y);
		return;
	}
	self.segments.push({ .kind = LINE, .p = { { x, y }, { }, { } } });
	self.pen = { x, y };
}

<* A quadratic Bezier from the pen to (x, y) with control point (cx, cy). *>
fn void Path.quad_to(&self, float cx, float cy, float x, float y) {
	self.segments.push({ .kind = QUAD, .p = { { cx, cy }, { x, y }, { } } });
	self.pen = { x, y };
}

<* A cubic Bezier from the pen to (x, y) with control points (c1x, c1y) and (c2x, c2y). *>
fn void Path.curve_to(&self, float c1x, float c1y, float c2x, float c2y, float x, float y) {
	self.segments.push({ .kind = CUBIC, .p = { { c1x, c1y }, { c2x, c2y }, { x, y } } });
	self.pen = { x, y };
}

<* Close the current contour with a line back to its start. *>
fn void Path.close(&self) {
	self.segments.push({ .kind = CLOSE });
	self.pen = self.start;
}

<*
 A circular arc around (cx, cy) of radius `r` from angle `start` to `end` in radians; angles grow clockwise on screen
 (y down), and the arc runs clockwise when `end` > `start`. It begins with a line from the pen, or a new contour when
 the path is empty.
*>
fn void Path.arc(&self, float cx, float cy, float r, float start, float end) {
	float[<2>] from = { cx + r * math::cos(start), cy + r * math::sin(start) };
	if (self.segments.len()) {
		self.line_to(from.x, from.y);
	} else {
		self.move_to(from.x, from.y);
	}
	ellipse_arc(self, { cx, cy }, { r, r }, 0, start, end - start);
}

<* A closed circle around (cx, cy) of radius `r`, as a contour of its own. *>
fn void Path.circle(&self, float cx, float cy, float r) {
	self.move_to(cx + r, cy);
	ellipse_arc(self, { cx, cy }, { r, r }, 0, 0, 2 * (float)math::PI);
	self.close();
}

<*
 An SVG elliptical arc from the pen to (x, y) (the `A` command): radii `rx` and `ry`, the ellipse turned by `rotation`
 degrees, the larger of the two possible arcs when `large`, and the clockwise one on screen when `sweep`.
*>
fn void Path.arc_to(&self, float rx, float ry, float rotation, bool large, bool sweep, float x, float y) {
	float[<2>] p0 = self.pen;
	float[<2>] p1 = { x, y };
	if (p0 == p1) return;
	rx = math::abs(rx);
	ry = math::abs(ry);
	if (rx == 0 || ry == 0) {
		self.line_to(x, y);
		return;
	}

	// the center parameterization of SVG 1.1, appendix F.6.5
	float phi = rotation * (float)math::PI / 180;
	float cos_phi = math::cos(phi);
	float sin_phi = math::sin(phi);
	float[<2>] h = (p0 - p1) / 2;
	float[<2>] q = { cos_phi * h.x + sin_phi * h.y, -sin_phi * h.x + cos_phi * h.y };
	float lambda = q.x * q.x / (rx * rx) + q.y * q.y / (ry * ry);
	if (lambda > 1) {
		// radii too small to reach: grow them until they do
		rx *= math::sqrt(lambda);
		ry *= math::sqrt(lambda);
	}
	float num = rx * rx * ry * ry - rx * rx * q.y * q.y - ry * ry * q.x * q.x;
	float den = rx * rx * q.y * q.y + ry * ry * q.x * q.x;
	float k = math::sqrt(math::max(0f, num / den));
	if (large == sweep) k = -k;
	float[<2>] c = { k * rx * q.y / ry, -k * ry * q.x / rx };
	float[<2>] center = { cos_phi * c.x - sin_phi * c.y, sin_phi * c.x + cos_phi * c.y };
	center += (p0 + p1) / 2;

	float start = angle({ (q.x - c.x) / rx, (q.y - c.y) / ry });
	float sweep_angle = angle({ (-q.x - c.x) / rx, (-q.y - c.y) / ry }) - start;
	float tau = 2 * (float)math::PI;
	if (sweep && sweep_angle < 0) sweep_angle += tau;
	if (!sweep && sweep_angle > 0) sweep_angle -= tau;
	ellipse_arc(self, center, { rx, ry }, phi, start, sweep_angle);
	self.pen = p1;
}

fn float angle(float[<2>] v) @private => math::atan2(v.y, v.x);

// Cubic Beziers along an ellipse with radii `r` turned by `phi`, from angle `start` over `sweep`, a quarter turn or less
// each; the pen is at the arc's start.
fn void ellipse_arc(Path* self, float[<2>] center, float[<2>] r, float phi, float start, float sweep) @private {
	int n = math::max(1, (int)math::ceil(math::abs(sweep) / ((float)math::PI / 2) - 0.001f));
	float step = sweep / n;
	float k = 4f / 3 * math::tan(step / 4); // control distance of a cubic that follows a unit circle over `step`
	float cos_phi = math::cos(phi);
	float sin_phi = math::sin(phi);
	for (int i = 0; i < n; i++) {
		float a0 = start + i * step;
		float a1 = a0 + step;
		float[<2>][3] unit = {
			{ math::cos(a0) - k * math::sin(a0), math::sin(a0) + k * math::cos(a0) },
			{ math::cos(a1) + k * math::sin(a1), math::sin(a1) - k * math::cos(a1) },
			{ math::cos(a1), math::sin(a1) },
		};
		float[<2>][3] p;
		foreach (j, u : unit) {
			float[<2>] e = u * r;
			p[j] = center + (float[<2>]) { cos_phi * e.x - sin_phi * e.y, sin_phi * e.x + cos_phi * e.y };
		}
		self.curve_to(p[0].x, p[0].y, p[1].x, p[1].y, p[2].x, p[2].y);
	}
}

<* One contour of a polyline: `len` points from `start`, and whether its last point joins its first. *>
struct Run {
	sz start;
	sz len;
	bool closed;
}

<* Contours of straight lines: what a path becomes when flattened. *>
struct Polyline {
	List{float[<2>]} points;
	List{Run} runs;
}

<* Start an empty polyline whose memory comes from `allocator`; release it with `free`. *>
fn void Polyline.init(&self, Allocator allocator) {
	self.points.init(allocator);
	self.runs.init(allocator);
}

<* Release the points and runs. *>
fn void Polyline.free(&self) {
	self.points.free();
	self.runs.free();
}

<* The points of contour `run`. *>
fn float[<2>][] Polyline.run_points(&self, Run run) => self.points.array_view()[run.start:run.len];

fn void begin_run(Polyline* self, float[<2>] p) @private {
	self.runs.push({ .start = self.points.len() });
	self.points.push(p);
	self.runs[self.runs.len() - 1].len = 1;
}

fn void add_point(Polyline* self, float[<2>] p) @private {
	if (!self.runs.len()) {
		begin_run(self, p);
		return;
	}
	Run* run = &self.runs[self.runs.len() - 1];
	if (self.points[run.start + run.len - 1] == p) return;
	self.points.push(p);
	run.len++;
}

<*
 The path as straight lines into `out`: each point scaled by `scale` and moved by `offset`, curves cut into lines that
 stay within `flatness` of them, in the units after scaling.
*>
fn void Path.flatten(
	&self,
	Polyline* out,
	float[<2>] scale = { 1, 1 },
	float[<2>] offset = { 0, 0 },
	float flatness = 0.2f
) {
	float[<2>] pen = offset; // a path that starts without move_to starts at its origin
	float[<2>] start = offset;
	bool open;
	foreach (s : self.segments) {
		float[<2>][3] p;
		foreach (i, q : s.p) p[i] = q * scale + offset;
		switch (s.kind) {
			case MOVE:
				begin_run(out, p[0]);
				pen = start = p[0];
				open = true;
				continue;
			case CLOSE:
				if (open) out.runs[out.runs.len() - 1].closed = true;
				open = false;
				pen = start;
				continue;
			default:
		}
		if (!open) {
			begin_run(out, pen); // a contour drawn on after a close starts where that one did
			open = true;
		}
		switch (s.kind) {
			case LINE:
				add_point(out, p[0]);
				pen = p[0];
			case QUAD:
				float[<2>] dd = pen - 2 * p[0] + p[1];
				int n = curve_segments(dd.length() / 4, flatness);
				for (int i = 1; i <= n; i++) {
					float t = (float)i / n;
					float u = 1 - t;
					add_point(out, u * u * pen + 2 * u * t * p[0] + t * t * p[1]);
				}
				pen = p[1];
			case CUBIC:
				float[<2>] a = pen - 2 * p[0] + p[1];
				float[<2>] b = p[0] - 2 * p[1] + p[2];
				int n = curve_segments(math::max(a.length(), b.length()) * 3 / 4, flatness);
				for (int i = 1; i <= n; i++) {
					float t = (float)i / n;
					float u = 1 - t;
					add_point(out, u * u * u * pen + 3 * u * u * t * p[0] + 3 * u * t * t * p[1] + t * t * t * p[2]);
				}
				pen = p[2];
			default:
		}
	}
}

// Lines for a curve whose largest distance from them is `deviation` with one line and shrinks with the square of
// their count.
fn int curve_segments(float deviation, float flatness) @private {
	return math::clamp((int)math::ceil(math::sqrt(deviation / flatness)), 1, 100);
}

<*
 Closed contours into `out` whose union, by the nonzero rule, is the stroke of every contour of `self`: `width` wide,
 with round joins and caps. Every contour winds the same way, so overlaps never cancel.
*>
fn void Polyline.stroke_outline(&self, Polyline* out, float width, float flatness = 0.2f) {
	float r = width / 2;
	foreach (run : self.runs) {
		float[<2>][] pts = self.run_points(run);
		sz edges = run.closed ? pts.len : pts.len - 1;
		for (sz i = 0; i < edges; i++) {
			float[<2>] a = pts[i];
			float[<2>] b = pts[(i + 1) % pts.len];
			float[<2>] d = b - a;
			float length = d.length();
			if (length == 0) continue;
			float[<2>] n = { -d.y / length * r, d.x / length * r };
			// winds as the circles below do: clockwise on screen
			begin_run(out, a - n);
			add_point(out, b - n);
			add_point(out, b + n);
			add_point(out, a + n);
			out.runs[out.runs.len() - 1].closed = true;
		}
		foreach (p : pts) add_circle(out, p, r, flatness);
	}
}

fn void add_circle(Polyline* out, float[<2>] center, float r, float flatness) @private {
	int n = 8;
	if (r > flatness) n = math::clamp((int)math::ceil((float)math::PI / math::acos(1 - flatness / r)), 8, 128);
	begin_run(out, center + (float[<2>]) { r, 0 });
	for (int i = 1; i < n; i++) {
		float a = 2 * (float)math::PI * i / n;
		add_point(out, center + (float[<2>]) { r * math::cos(a), r * math::sin(a) });
	}
	out.runs[out.runs.len() - 1].closed = true;
}

<* Add the contours to `r` as lines, each closed; points are clamped into the raster's width as it needs. *>
fn void Polyline.rasterize(&self, text::Raster* r) {
	float right = (float)r.width - 1;
	foreach (run : self.runs) {
		float[<2>][] pts = self.run_points(run);
		if (pts.len < 2) continue;
		r.move_to(math::clamp(pts[0].x, 0f, right), pts[0].y);
		foreach (p : pts[1..]) r.line_to(math::clamp(p.x, 0f, right), p.y);
	}
	r.close();
}

<* An edge of a filled polyline, from top to bottom; `winding` is +1 when the contour runs down, -1 when it runs up. *>
struct Edge @private {
	float[<2>] top;
	float[<2>] bottom;
	int winding;
}

fn float x_at(Edge* e, float y) @private {
	if (e.bottom.y == e.top.y) return e.top.x;
	return e.top.x + (e.bottom.x - e.top.x) * (y - e.top.y) / (e.bottom.y - e.top.y);
}

<*
 Triangles covering the inside of the contours by `rule`, three points each, into `out`; every contour counts as
 closed. The inside is cut into horizontal bands at each point and crossing, and each band into trapezoids.
*>
fn void Polyline.triangles(&self, List{float[<2>]}* out, FillRule rule = NONZERO) {
	@pool() {
		List{Edge} edges;
		edges.tinit();
		List{float} ys;
		ys.tinit();
		foreach (run : self.runs) {
			float[<2>][] pts = self.run_points(run);
			if (pts.len < 3) continue;
			foreach (i, a : pts) {
				float[<2>] b = pts[(i + 1) % pts.len];
				ys.push(a.y);
				if (a.y == b.y) continue;
				edges.push(a.y < b.y ? (Edge) { a, b, 1 } : (Edge) { b, a, -1 });
			}
		}
		// shortcut: every pair of edges is tested for a crossing, quadratic in their count; fine for canvases of
		// hundreds of edges, sweep with an active list when charts reach thousands
		Edge[] e = edges.array_view();
		for (sz i = 0; i < e.len; i++) {
			for (sz j = i + 1; j < e.len; j++) {
				if (try y = crossing(e[i], e[j])) ys.push(y);
			}
		}
		float[] bands = ys.array_view();
		quicksort(bands);

		List{Edge*} active;
		active.tinit();
		float y0 = bands.len ? bands[0] : 0;
		for (sz i = 1; i < bands.len; i++) {
			float y1 = bands[i];
			if (y1 - y0 < 1e-4f) continue; // too thin to fill alone; it joins the next band
			float mid = (y0 + y1) / 2;
			active.clear();
			// by the middle, so a crossing that rounds a hair past an edge's end keeps the edge
			foreach (&edge : e) if (edge.top.y <= mid && edge.bottom.y > mid) active.push(edge);
			Edge*[] row = active.array_view();
			insertionsort(row, fn int (Edge* a, Edge* b, float y) => (int)math::sign(x_at(a, y) - x_at(b, y)), mid);

			int winding = 0;
			Edge* left = null;
			foreach (edge : row) {
				bool was_inside = inside(winding, rule);
				winding += edge.winding;
				bool now_inside = inside(winding, rule);
				if (!was_inside && now_inside) left = edge;
				if (was_inside && !now_inside && left) {
					float[<2>] a = { x_at(left, y0), y0 };
					float[<2>] b = { x_at(edge, y0), y0 };
					float[<2>] c = { x_at(edge, y1), y1 };
					float[<2>] d = { x_at(left, y1), y1 };
					out.push(a);
					out.push(b);
					out.push(c);
					out.push(a);
					out.push(c);
					out.push(d);
				}
			}
			y0 = y1;
		}
	};
}

<* How many times the contours wind around `p`, each counted as closed: + for downward edges right of `p`. *>
fn int Polyline.winding_at(&self, float[<2>] p) {
	int winding = 0;
	foreach (run : self.runs) {
		float[<2>][] pts = self.run_points(run);
		if (pts.len < 3) continue;
		foreach (i, a : pts) {
			float[<2>] b = pts[(i + 1) % pts.len];
			if ((a.y <= p.y) == (b.y <= p.y)) continue; // does not cross the row of `p`
			float x = a.x + (b.x - a.x) * (p.y - a.y) / (b.y - a.y);
			if (x > p.x) winding += a.y < b.y ? 1 : -1;
		}
	}
	return winding;
}

fn bool inside(int winding, FillRule rule) @private => rule == EVEN_ODD ? (winding & 1) != 0 : winding != 0;

// The y where two edges cross strictly between their ends, if they do.
fn float? crossing(Edge a, Edge b) @private {
	float y0 = math::max(a.top.y, b.top.y);
	float y1 = math::min(a.bottom.y, b.bottom.y);
	if (y1 <= y0) return NOT_FOUND~;
	float d0 = x_at(&a, y0) - x_at(&b, y0);
	float d1 = x_at(&a, y1) - x_at(&b, y1);
	if (d0 * d1 >= 0) return NOT_FOUND~;
	return y0 + (y1 - y0) * d0 / (d0 - d1);
}
