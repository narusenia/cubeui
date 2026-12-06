// Glyph atlas: one 8-bit coverage texture that glyphs are rasterized into once and reused from.
module text;
import text::logging, std::collections::map, std::math;

// c3fmt off: c3fmt 0.3.4 does not know `excuse` and indents it
<* The atlas has no room left for a glyph. *>
excuse ATLAS_FULL;
// c3fmt on

<* Where a glyph sits in the atlas, and where to place it relative to the pen (see Bitmap). *>
struct AtlasGlyph {
	uint x, y, width, height;
	int left, top;
}

<* A coverage texture with glyphs packed on shelves, and where each glyph sits in it. *>
struct Atlas {
	Allocator allocator;
	char[] pixels; // width * height coverage bytes, row by row
	uint width, height;
	uint max_height; // the atlas doubles its height when full, up to this
	uint shelf_x, shelf_y, shelf_height; // glyphs are packed left to right on shelves stacked downwards
	HashMap{ulong, AtlasGlyph} glyphs;
	uint rasterized; // glyphs rasterized so far
	bool dirty; // pixels changed since the renderer last uploaded them
	bool full; // a glyph did not fit; warned once
}

<* Empty pixels between glyphs, so linear sampling never reads a neighbour. *>
const uint GAP = 1;

<*
 Start an empty `width` x `height` atlas whose memory comes from `allocator`; release it with `free`. When full it
 grows downwards, doubling its height up to `max_height`; glyph positions never move.
*>
fn void Atlas.init(&self, Allocator allocator, uint width = 1024, uint height = 1024, uint max_height = 8192) {
	*self = { .allocator = allocator, .width = width, .height = height, .max_height = max(height, max_height) };
	self.pixels = alloc::new_array(allocator, char, (sz)width * height);
	self.glyphs.init(allocator);
}

// Double the height, up to max_height; the rows already packed keep their place.
fn void grow(Atlas* self) @private {
	uint height = min(self.height * 2, self.max_height);
	char[] pixels = alloc::new_array(self.allocator, char, (sz)self.width * height);
	pixels[:self.pixels.len] = self.pixels[..];
	alloc::free(self.allocator, self.pixels.ptr);
	self.pixels = pixels;
	self.height = height;
	self.dirty = true;
	logging::debug("glyph atlas grown to %dx%d after %d glyphs", self.width, height, self.rasterized);
}

<* Release the pixels and the glyph table. *>
fn void Atlas.free(&self) {
	self.glyphs.free();
	alloc::free(self.allocator, self.pixels.ptr);
	*self = { };
}

<*
 The glyph `id` of `font` at `size` pixels with the outline of `optical` pixels (0: `size`; see `Font.rasterize`),
 rasterized on first use. One atlas serves several fallback chains, told apart by their number and the place in them.
*>
fn AtlasGlyph? Atlas.get(&self, Font* font, uint id, float size, float optical = 0) {
	if (optical <= 0 || optical == size) optical = 0;
	// glyph ids fit 16 bits in OpenType; sizes differ from 1/64 px up to 16383 px, optical sizes from 1/8 px up to 511 px
	ulong low = ((ulong)(size * 64) & 0xFFFFF) | ((ulong)(optical * 8) & 0xFFF) << 20;
	ulong key = ((ulong)font.chain << 8 | font.id) << 48 | (ulong)id << 32 | low;
	if (try g = self.glyphs.get(key)) return g;

	@pool() {
		return self.put(key, font.rasterize(id, size, tmem, optical));
	};
}

<*
 Where the bitmap kept under `key` sits, if one is. Keys with the top bit set are free for other users, such as icons;
 glyph keys never set it.
*>
fn AtlasGlyph? Atlas.find(&self, ulong key) => self.glyphs.get(key);

<* Copy `b` into a free spot and keep it under `key`; an empty bitmap takes no room. *>
fn AtlasGlyph? Atlas.put(&self, ulong key, Bitmap b) {
	self.rasterized++;
	AtlasGlyph g = { .width = b.width, .height = b.height, .left = b.left, .top = b.top };
	if (b.width > 0) {
		if (self.shelf_x + b.width > self.width) {
			self.shelf_y += self.shelf_height + GAP;
			self.shelf_x = 0;
			self.shelf_height = 0;
		}
		while (b.width <= self.width && self.shelf_y + b.height > self.height && self.height < self.max_height) {
			grow(self);
		}
		if (b.width > self.width || self.shelf_y + b.height > self.height) {
			if (!self.full) {
				logging::warn(
					"the %dx%d glyph atlas is full after %d glyphs; glyphs that do not fit are not drawn",
					self.width,
					self.height,
					self.rasterized
				);
				self.full = true;
			}
			return ATLAS_FULL~;
		}

		g.x = self.shelf_x;
		g.y = self.shelf_y;
		for (uint row = 0; row < b.height; row++) {
			sz at = (sz)(g.y + row) * self.width + g.x;
			self.pixels[at:b.width] = b.pixels[(sz)row * b.width:b.width];
		}

		self.shelf_x += b.width + GAP;
		self.shelf_height = math::max(self.shelf_height, b.height);
		self.dirty = true;
	}

	self.glyphs.set(key, g);
	return g;
}
