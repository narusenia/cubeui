// Images: PNG files decoded with stb_image into one RGBA atlas that the backend samples.
module qbui;
import std::io::file, std::math, std::collections::list;

// c3fmt off: c3fmt 0.3.4 does not know `excuse` and indents it
<* The file could not be read or is not a PNG that stb_image decodes. *>
excuse IMAGE_UNREADABLE;
<* The image atlas has no room left for the image. *>
excuse IMAGE_ATLAS_FULL;
// c3fmt on

<* Size of the image atlas in pixels, each side; it is allocated with the first image. *>
const uint IMAGE_ATLAS_SIZE = 2048;

<* An image in the App's image atlas: where it sits, in pixels. Draw it with `cx.image`. *>
struct Image {
	uint x, y, width, height;
	float scale; // image pixels per logical pixel, such as 2 for an @2x file; 0 = 1
}

<* RGBA pixels (premultiplied alpha) of every loaded image, packed on shelves like the glyph atlas. *>
struct Images {
	char[] pixels; // width * height * 4 bytes, row by row
	uint width, height;
	uint shelf_x, shelf_y, shelf_height;
	bool dirty; // pixels changed since the backend last uploaded them
}

<* Empty pixels between images, so linear sampling never reads a neighbour. *>
const uint IMAGE_GAP = 1;

extern fn char* stbi_load_from_memory(char* buffer, CInt len, CInt* x, CInt* y, CInt* channels, CInt desired) @private;
extern fn void stbi_image_free(void* data) @private;

<*
 Decode the PNG file at `path` into the image atlas. `scale` is how many of its pixels make a logical pixel: 2 for an
 image drawn for 2x displays (`logo@2x.png`), so it keeps the size of the 1x one and stays sharp there. The image
 lives until the App is freed.
 @require scale > 0
*>
fn Image? App.load_image(&self, String path, float scale = 1) {
	@pool() {
		char[] bytes = file::load_temp(path) ?? IMAGE_UNREADABLE~!;
		CInt w;
		CInt h;
		CInt channels;
		char* rgba = stbi_load_from_memory(bytes.ptr, (CInt)bytes.len, &w, &h, &channels, 4);
		if (!rgba) return IMAGE_UNREADABLE~;
		defer stbi_image_free(rgba);
		Image image = self.images.add(self.allocator, rgba[:(sz)w * h * 4], (uint)w, (uint)h)!;
		image.scale = scale;
		return image;
	};
}

<*
 Copy `w` x `h` RGBA pixels with straight alpha into a free spot of the atlas, premultiplied, allocating the atlas
 from `allocator` the first time.
*>
fn Image? Images.add(&self, Allocator allocator, char[] rgba, uint w, uint h) {
	if (!self.pixels.len) {
		self.width = self.height = IMAGE_ATLAS_SIZE;
		self.pixels = alloc::new_array(allocator, char, (sz)self.width * self.height * 4);
	}

	if (self.shelf_x + w > self.width) {
		self.shelf_y += self.shelf_height + IMAGE_GAP;
		self.shelf_x = self.shelf_height = 0;
	}
	if (w > self.width || self.shelf_y + h > self.height) return IMAGE_ATLAS_FULL~;

	Image image = { self.shelf_x, self.shelf_y, w, h, 1 };
	for (uint row = 0; row < h; row++) {
		sz to = ((sz)(image.y + row) * self.width + image.x) * 4;
		char[] line = self.pixels[to:(sz)w * 4];
		line[..] = rgba[(sz)row * w * 4:(sz)w * 4];
		for (sz i = 0; i < line.len; i += 4) {
			uint a = line[i + 3];
			for (sz c = i; c < i + 3; c++) line[c] = (char)((line[c] * a + 127) / 255);
		}
	}
	self.shelf_x += w + IMAGE_GAP;
	self.shelf_height = math::max(self.shelf_height, h);
	self.dirty = true;
	return image;
}

<* Free the atlas pixels. *>
fn void Images.free(&self, Allocator allocator) {
	if (self.pixels.len) alloc::free(allocator, self.pixels.ptr);
	*self = { };
}

<*
 An image element: `cx.image(logo, { .w = 64 })`. Without `w` and `h` it is as many logical pixels as the image has
 pixels, divided by its scale; with one of them, the other keeps the image's aspect ratio.
*>
macro void Cx.image(&self, Image image, Style style = { }, ...) {
	self.open(style, $$FILE, $$LINE);
	attach_all(self, ...$vaarg);
	self.parent.image = image;
	self.close();
}

<* The image's size for layout: `style`'s w and h, with what is missing taken from the image. *>
fn float[<2>] image_size(Image image, Style* style) @private {
	float w = style.w;
	float h = style.h;
	if (!w && !h) return { image.width / (image.scale ?: 1), image.height / (image.scale ?: 1) };
	if (!w) w = h * image.width / image.height;
	if (!h) h = w * image.height / image.width;
	return { w, h };
}

<* The quad of an image element, sampling its pixels from the image atlas. *>
fn void push_image(Element* e, List{Quad}* out, Clip clip) @private {
	Image image = e.image;
	push_clipped(
		out,
		{
			.bounds = { e.rect.x, e.rect.y, e.rect.w, e.rect.h },
			.background = { 1, 1, 1, 1 },
			.params = { e.style.rounded, 0, 0, 2 },
			.uv = { image.x, image.y, image.width, image.height },
		},
		clip
	);
}
