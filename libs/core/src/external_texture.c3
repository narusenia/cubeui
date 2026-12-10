// External GPU textures composited directly into qbui quads without CPU readback.
module qbui;
import std::collections::list;

<*
 An externally rendered GPU texture to composite inside an element: `handle` is the native backend texture handle
 (`id<MTLTexture>` on macOS Metal, `VkImageView` on Vulkan); null draws nothing. The caller owns the GPU texture and
 keeps it valid until the frame's command buffer completes.
*>
struct ExternalTexture {
	void* handle;
	uint width, height; // physical pixels; informational
}

<*
 An element filled directly by an externally rendered GPU texture `texture`, respecting rounded corners, clip, fade and
 layout sizing: `cx.external_texture(tex, { .grow = 1, .rounded = 6 })`.
*>
macro void Cx.external_texture(&self, ExternalTexture texture, Style style = { }, ...) {
	self.open(style, $$FILE, $$LINE);
	attach_all(self, ...$vaarg);
	self.parent.external_texture = texture;
	self.close();
}

<* Physical pixels per logical pixel of the current window (1 when headless). *>
fn float Cx.scale(&self) {
	Window* w = self.window();
	return w && w.surface ? w.surface.scale() : 1;
}

<* Whether `quad` composites an external GPU texture. *>
fn bool is_external_texture(Quad* quad) => quad.params[3] == 7;

<* The index into `Surface.draw`'s `external_textures` slice for an external texture quad. *>
fn sz external_texture_index(Quad* quad) => (sz)quad.params[1];

<* The quad of an external texture element: kind 7, slot index in params.y and normalized UV [0, 1]. *>
fn void push_external_texture(Element* e, List{Quad}* out, Clip clip, List{ExternalTexture}* textures) @private {
	if (!e.external_texture.handle || !textures) return;
	sz index = textures.len();
	textures.push(e.external_texture);
	push_clipped(
		out,
		{
			.bounds = { e.rect.x, e.rect.y, e.rect.w, e.rect.h },
			.background = { 1, 1, 1, 1 },
			.params = { e.style.rounded, (float)index, 0, 7 },
			.uv = { 0, 0, 1, 1 },
		},
		clip
	);
}
