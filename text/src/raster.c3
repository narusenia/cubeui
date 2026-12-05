// Coverage rasterizer for glyph outlines: lines accumulate signed area per pixel, a running sum
// over each row turns it into coverage (the font-rs method). Coordinates are pixels, y down.
module text;
import std::math;

<* Signed-area accumulator that turns glyph outlines into coverage. Coordinates are pixels, y down. *>
struct Raster {
	uint width, height;
	float[] acc; // width * height + 1 cells; the extra one catches the right edge of the last row
	float x, y; // pen position
	float start_x, start_y;
}

<* Largest distance in pixels between a curve and the line segments that replace it. *>
const float FLATNESS = 0.2;

<* Size the raster to `width` x `height` pixels, all empty. Cells come from `allocator`; release them with `free`. *>
fn void Raster.init(&self, Allocator allocator, uint width, uint height) {
	*self = { .width = width, .height = height };
	self.acc = alloc::new_array(allocator, float, (sz)width * height + 1);
}

<* Release the cells, with the allocator given to `init`. *>
fn void Raster.free(&self, Allocator allocator) => alloc::free(allocator, self.acc.ptr);

<* Close the current contour and start a new one at (x, y). *>
fn void Raster.move_to(&self, float x, float y) {
	self.close();
	self.x = self.start_x = x;
	self.y = self.start_y = y;
}

<* Add a straight edge from the pen to (x, y). *>
fn void Raster.line_to(&self, float x, float y) {
	self.line(self.x, self.y, x, y);
	self.x = x;
	self.y = y;
}

<* Add a quadratic Bezier from the pen to (x, y) with control point (cx, cy), as line segments. *>
fn void Raster.quadratic_to(&self, float cx, float cy, float x, float y) {
	float ddx = self.x - 2 * cx + x;
	float ddy = self.y - 2 * cy + y;
	int n = segments(math::sqrt(ddx * ddx + ddy * ddy) / 8);

	float x0 = self.x;
	float y0 = self.y;
	for (int i = 1; i <= n; i++) {
		float t = (float)i / n;
		float u = 1 - t;
		self.line_to(u * u * x0 + 2 * u * t * cx + t * t * x, u * u * y0 + 2 * u * t * cy + t * t * y);
	}
}

<* Add a cubic Bezier from the pen to (x, y) with control points (c1x, c1y) and (c2x, c2y), as line segments. *>
fn void Raster.cubic_to(&self, float c1x, float c1y, float c2x, float c2y, float x, float y) {
	float ax = self.x - 2 * c1x + c2x;
	float ay = self.y - 2 * c1y + c2y;
	float bx = c1x - 2 * c2x + x;
	float by = c1y - 2 * c2y + y;
	float dd = math::max(math::sqrt(ax * ax + ay * ay), math::sqrt(bx * bx + by * by));
	int n = segments(dd * 3 / 4);

	float x0 = self.x;
	float y0 = self.y;
	for (int i = 1; i <= n; i++) {
		float t = (float)i / n;
		float u = 1 - t;
		float a = u * u * u;
		float b = 3 * u * u * t;
		float c = 3 * u * t * t;
		float d = t * t * t;
		self.line_to(a * x0 + b * c1x + c * c2x + d * x, a * y0 + b * c1y + c * c2y + d * y);
	}
}

<* Close the current contour with a line back to its start. *>
fn void Raster.close(&self) {
	if (self.x != self.start_x || self.y != self.start_y) self.line_to(self.start_x, self.start_y);
}

<* Line segments needed for a curve whose deviation per segment shrinks with the square of their count. *>
fn int segments(float deviation) @private {
	return math::clamp((int)math::ceil(math::sqrt(deviation / FLATNESS)), 1, 64);
}

<*
 Add the signed area of one edge. Points must lie inside the raster horizontally; callers pad by a pixel.
*>
fn void Raster.line(&self, float x0, float y0, float x1, float y1) {
	if (y0 == y1) return;
	float dir = 1;
	if (y0 > y1) {
		dir = -1;
		@swap(x0, x1);
		@swap(y0, y1);
	}

	float dxdy = (x1 - x0) / (y1 - y0);
	float x = x0;
	if (y0 < 0) x -= y0 * dxdy;
	int row_end = math::min((int)self.height, (int)math::ceil(y1));
	for (int row = math::max(0, (int)y0); row < row_end; row++) {
		float dy = math::min((float)(row + 1), y1) - math::max((float)row, y0);
		float xnext = x + dxdy * dy;
		add_row(self, row, x, xnext, dy * dir);
		x = xnext;
	}
}

<* Add to `r` the signed area `d` of the part of an edge that crosses `row` from `x` to `xnext`. *>
fn void add_row(Raster* r, int row, float x, float xnext, float d) @private {
	// stepping along the edge can round a hair outside the raster even when its ends are inside
	float last = (float)r.width - 1;
	x = math::clamp(x, 0f, last);
	xnext = math::clamp(xnext, 0f, last);
	sz start = (sz)row * r.width;
	float left = math::min(x, xnext);
	float right = math::max(x, xnext);
	float left_floor = math::floor(left);
	int li = (int)left_floor;
	float right_ceil = math::ceil(right);
	int ri = (int)right_ceil;
	if (ri <= li + 1) {
		// the edge stays within one pixel column on this row
		float xmf = 0.5f * (x + xnext) - left_floor;
		r.acc[start + li] += d - d * xmf;
		r.acc[start + li + 1] += d * xmf;
		return;
	}

	float s = 1 / (right - left);
	float lf = left - left_floor;
	float a0 = 0.5f * s * (1 - lf) * (1 - lf);
	float rf = right - right_ceil + 1;
	float am = 0.5f * s * rf * rf;
	r.acc[start + li] += d * a0;
	if (ri == li + 2) {
		r.acc[start + li + 1] += d * (1 - a0 - am);
	} else {
		float a1 = s * (1.5f - lf);
		r.acc[start + li + 1] += d * (a1 - a0);
		for (int xi = li + 2; xi < ri - 1; xi++) r.acc[start + xi] += d * s;
		float a2 = a1 + (float)(ri - li - 3) * s;
		r.acc[start + ri - 1] += d * (1 - a2 - am);
	}
	r.acc[start + ri] += d * am;
}

<*
 Write 8-bit coverage, row by row, into `out` (width * height bytes), by the nonzero winding rule, or by the even-odd
 rule when `even_odd` is set.
*>
fn void Raster.fill(&self, char[] out, bool even_odd = false) {
	self.close();

	float sum = 0;
	for (sz i = 0; i < out.len; i++) {
		sum += self.acc[i];
		float coverage = math::abs(sum);
		if (even_odd) {
			coverage -= 2 * math::floor(coverage / 2); // the winding count modulo 2, kept fractional at edges
			if (coverage > 1) coverage = 2 - coverage;
		}
		out[i] = (char)(math::min(coverage, 1.0f) * 255 + 0.5f);
	}
}
