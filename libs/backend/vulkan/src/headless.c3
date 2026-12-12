// Rendering into an offscreen image and reading the pixels back, for image tests.
module qbui_vulkan;
import qbui, text, qbui_vulkan::vk;

<* An offscreen RGBA image, the renderer that draws into it and the buffer its pixels are read back through. *>
struct Headless {
	Renderer renderer;
	VkImage image;
	VkDeviceMemory memory;
	VkImageView view;
	VkFramebuffer framebuffer;
	Buffer readback;
	uint width, height; // physical pixels
	float scale;
}

<* A `width` x `height` logical-pixel target at `scale` physical pixels per logical pixel; cleans up when it fails. *>
fn Headless*? open_headless(Headless* self, uint width, uint height, float scale = 1, ExternalGpu* external = null) {
	*self = { };
	defer catch self.close();
	open_target(self, width, height, scale, external)!;
	return self;
}

fn void? open_target(Headless* self, uint width, uint height, float scale, ExternalGpu* external) @private {
	self.scale = scale;
	self.width = (uint)(width * scale);
	self.height = (uint)(height * scale);
	Renderer* r = &self.renderer;
	r.init(vk::FORMAT_R8G8B8A8_UNORM, vk::IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL, external: external)!;
	r.create_image(
		self.width,
		self.height,
		vk::FORMAT_R8G8B8A8_UNORM,
		vk::IMAGE_USAGE_COLOR_ATTACHMENT | vk::IMAGE_USAGE_TRANSFER_SRC,
		&self.image,
		&self.memory,
		&self.view
	)!;
	VkFramebufferCreateInfo info = {
		.s_type = vk::STRUCTURE_TYPE_FRAMEBUFFER_CREATE_INFO,
		.render_pass = r.render_pass,
		.attachment_count = 1,
		.attachments = &self.view,
		.width = self.width,
		.height = self.height,
		.layers = 1
	};
	check(vk::create_framebuffer(r.device, &info, null, &self.framebuffer), "vkCreateFramebuffer")!;
	self.readback.ensure(r, (VkDeviceSize)self.width * self.height * 4, vk::BUFFER_USAGE_TRANSFER_DST)!;
}

<* Release the image, the framebuffer and the renderer. *>
fn void Headless.close(&self) {
	Renderer* r = &self.renderer;
	if (r.device) {
		vk::device_wait_idle(r.device);
		self.readback.free(r);
		if (self.framebuffer) vk::destroy_framebuffer(r.device, self.framebuffer, null);
		if (self.view) vk::destroy_image_view(r.device, self.view, null);
		if (self.image) vk::destroy_image(r.device, self.image, null);
		if (self.memory) vk::free_memory(r.device, self.memory, null);
	}
	r.free();
	*self = { };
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
	Renderer* r = &self.renderer;
	VkCommandBuffer cmd = r.begin()!;
	float[<2>] size = { self.width / self.scale, self.height / self.scale };
	r.draw(
		self.framebuffer,
		self.width,
		self.height,
		clear,
		quads,
		size,
		self.scale,
		glyphs,
		images,
		shaders,
		external_textures
	);
	VkBufferImageCopy region = {
		.image_subresource = { vk::IMAGE_ASPECT_COLOR, 0, 0, 1 },
		.image_extent = { self.width, self.height, 1 }
	};
	vk::cmd_copy_image_to_buffer(
		cmd,
		self.image,
		vk::IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL,
		self.readback.buffer,
		1,
		&region
	);
	VkMemoryBarrier to_host = {
		.s_type = vk::STRUCTURE_TYPE_MEMORY_BARRIER,
		.src_access_mask = vk::ACCESS_TRANSFER_WRITE,
		.dst_access_mask = vk::ACCESS_HOST_READ
	};
	vk::cmd_pipeline_barrier(
		cmd,
		vk::PIPELINE_STAGE_TRANSFER,
		vk::PIPELINE_STAGE_HOST,
		0,
		1,
		&to_host,
		0,
		null,
		0,
		null
	);
	r.submit()!;
	r.wait()!;

	char[] pixels = alloc::new_array(allocator, char, (sz)self.width * self.height * 4);
	mem::copy(pixels.ptr, self.readback.mapped, pixels.len);
	return pixels;
}
