// Color glyphs, such as emoji: what the engines share to turn layers of outlines or embedded PNG images into RGBA
// bitmaps with straight alpha.
module text;
import std::math;

extern fn char* stbi_load_from_memory(char* buffer, CInt len, CInt* x, CInt* y, CInt* channels, CInt desired) @private;
extern fn void stbi_image_free(void* data) @private;

<*
 An empty bitmap of glyph box `e` scaled by `k` from font units to pixels, with a pixel of padding on each side, and
 `channels` bytes a pixel allocated from `allocator`; color bitmaps take 4.
*>
fn Bitmap box_bitmap(GlyphBox e, float k, uint channels, Allocator allocator) @private {
	if (e.width == 0 || e.height == 0) return { };
	int x0 = (int)math::floor(e.x_bearing * k) - 1;
	int x1 = (int)math::ceil((float)(e.x_bearing + e.width) * k) + 1;
	int top = (int)math::ceil(e.y_bearing * k) + 1;
	int bottom = (int)math::floor((float)(e.y_bearing + e.height) * k) - 1;
	Bitmap b = {
		.width = (uint)(x1 - x0),
		.height = (uint)(top - bottom),
		.left = x0,
		.top = top,
		.color = channels == 4
	};
	b.pixels = alloc::new_array(allocator, char, (sz)b.width * b.height * channels);
	return b;
}

<* Paint `coverage`, one byte a pixel of `b`, in `color` (r, g, b, a) over the RGBA pixels of `b`. *>
fn void blend_coverage(Bitmap* b, char[] coverage, char[4] color) @private {
	for (sz i = 0; i < coverage.len; i++) {
		float src = coverage[i] / 255f * color[3] / 255f;
		if (src <= 0) continue;
		char[] dst = b.pixels[i * 4:4];
		float below = dst[3] / 255f * (1 - src);
		float alpha = src + below;
		for (int c = 0; c < 3; c++) dst[c] = (char)math::round((color[c] * src + dst[c] * below) / alpha);
		dst[3] = (char)math::round(alpha * 255);
	}
}

<*
 The PNG image `png` of a glyph, scaled down or up by averaging into the box `e` (font units) at `k` pixels a unit;
 an empty bitmap when the image does not decode.
*>
fn Bitmap png_bitmap(char[] png, GlyphBox e, float k, Allocator allocator) @private {
	CInt w;
	CInt h;
	CInt channels;
	char* rgba = stbi_load_from_memory(png.ptr, (CInt)png.len, &w, &h, &channels, 4);
	if (!rgba) return { };
	defer stbi_image_free(rgba);

	Bitmap b = box_bitmap(e, k, 4, allocator);
	if (!b.pixels.len) return b;
	// the image fills the box without its padding
	float sx = (float)w / (float)(b.width - 2);
	float sy = (float)h / (float)(b.height - 2);
	for (uint y = 1; y + 1 < b.height; y++) {
		for (uint x = 1; x + 1 < b.width; x++) {
			average(
				rgba[:(sz)w * h * 4],
				w,
				h,
				(float)(x - 1) * sx,
				(float)(y - 1) * sy,
				sx,
				sy,
				b.pixels[((sz)y * b.width + x) * 4:4]
			);
		}
	}
	return b;
}

// The average of the `w` x `h` RGBA image over the rectangle at `x`, `y` of `sw` x `sh` pixels, weighted by alpha
// so transparent pixels do not darken the edges, into `out`.
fn void average(char[] rgba, int w, int h, float x, float y, float sw, float sh, char[] out) @private {
	int x0 = (int)x;
	int y0 = (int)y;
	int x1 = math::min((int)math::ceil(x + sw), w);
	int y1 = math::min((int)math::ceil(y + sh), h);
	float[4] sum;
	float count = 0;
	for (int j = y0; j < y1; j++) {
		for (int i = x0; i < x1; i++) {
			char[] p = rgba[((sz)j * w + i) * 4:4];
			float a = p[3];
			sum[0] += p[0] * a;
			sum[1] += p[1] * a;
			sum[2] += p[2] * a;
			sum[3] += a;
			count++;
		}
	}
	if (count == 0 || sum[3] == 0) return;
	for (int c = 0; c < 3; c++) out[c] = (char)math::round(sum[c] / sum[3]);
	out[3] = (char)math::round(sum[3] / count);
}
