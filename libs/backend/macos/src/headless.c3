// Rendering into an offscreen texture and reading the pixels back, for image tests.
module qbui_macos;
import qbui, text, std::os::darwin::objc;

// Metal's enum values used here, from the Metal headers.
const ulong TEXTURE_USAGE_SHADER_READ @private = 1;
const ulong TEXTURE_USAGE_RENDER_TARGET @private = 4;
const ulong STORAGE_MANAGED @private = 1;

<* An offscreen RGBA texture and the renderer that draws into it. *>
struct Headless {
	Renderer renderer;
	ObjId texture;
	uint width, height; // physical pixels
	float scale;
}

<* A `width` x `height` logical-pixel target at `scale` physical pixels per logical pixel; cleans up when it fails. *>
fn Headless*? open_headless(
	Headless* self,
	uint width,
	uint height,
	float scale = 1,
	void* external_device = null,
	void* external_queue = null
) {
	void* pool = objc::pool_push();
	defer objc::pool_pop(pool);
	defer catch self.close();
	open_target(self, width, height, scale, (ObjId)external_device, (ObjId)external_queue)!;
	return self;
}

fn void? open_target(
	Headless* self,
	uint width,
	uint height,
	float scale,
	ObjId external_device,
	ObjId external_queue
) @private {
	self.scale = scale;
	self.width = (uint)(width * scale);
	self.height = (uint)(height * scale);
	self.renderer.init(MTLPixelFormat.RGBA8_UNORM, external_device, external_queue)!;

	ObjId desc = objc::@class("MTLTextureDescriptor")
		.send(
			ObjId,
			"texture2DDescriptorWithPixelFormat:width:height:mipmapped:",
			MTLPixelFormat.RGBA8_UNORM,
			(ulong)self.width,
			(ulong)self.height,
			false
		);
	desc.send_void("setUsage:", TEXTURE_USAGE_RENDER_TARGET | TEXTURE_USAGE_SHADER_READ);
	// managed, not private, so the CPU can read it back after a synchronize
	desc.send_void("setStorageMode:", STORAGE_MANAGED);
	self.texture = self.renderer.device.send(ObjId, "newTextureWithDescriptor:", desc);
	if (!self.texture) return failed("newTextureWithDescriptor", null)~;
}

<* Release the texture and the renderer. *>
fn void Headless.close(&self) {
	if (self.texture) self.texture.release();
	self.renderer.free();
	self.texture = null;
}

<*
 Draw and return the RGBA pixels, row by row from the top. The pixels are allocated with `allocator`; the caller
 frees them.
*>
fn char[]? Headless.render(
	&self,
	Color clear,
	Quad[] quads,
	Allocator allocator,
	text::Atlas* glyphs = null,
	Images* images = null,
	ShaderSource[] shaders = { },
	ExternalTexture[] external_textures = { }
) {
	void* pool = objc::pool_push();
	defer objc::pool_pop(pool);
	ObjId cmd = self.renderer.queue.send(ObjId, "commandBuffer");
	if (!cmd) return failed("commandBuffer", null)~;

	float[<2>] size = { self.width / self.scale, self.height / self.scale };
	self.renderer.encode(cmd, self.texture, clear, quads, size, self.scale, glyphs, images, shaders, external_textures);
	ObjId blit = cmd.send(ObjId, "blitCommandEncoder");
	blit.send_void("synchronizeResource:", self.texture);
	blit.send_void("endEncoding");
	cmd.send_void("commit");
	cmd.send_void("waitUntilCompleted");

	char[] pixels = alloc::new_array(allocator, char, (sz)self.width * self.height * 4);
	self.texture.send_void(
		"getBytes:bytesPerRow:fromRegion:mipmapLevel:",
		(void*)pixels.ptr,
		(ulong)self.width * 4,
		(MtlRegion) { .w = self.width, .h = self.height, .d = 1 },
		(ulong)0
	);
	return pixels;
}
