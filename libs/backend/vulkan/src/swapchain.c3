// Presenting frames to a window surface: the swapchain of one window, drawn by the Renderer its windows share.
module qbui_vulkan;
import qbui, text, std::math, qbui_vulkan::vk, qbui_vulkan::logging;

<* Most swapchain images a window uses; drivers give two or three. *>
const uint MAX_SWAPCHAIN_IMAGES = 8;

<* Instance extensions a Renderer that presents to X11 windows needs. *>
const ZString[2] XLIB_INSTANCE_EXTENSIONS = { "VK_KHR_surface", "VK_KHR_xlib_surface" };
<* Instance extensions a Renderer that presents to Win32 windows needs. *>
const ZString[2] WIN32_INSTANCE_EXTENSIONS = { "VK_KHR_surface", "VK_KHR_win32_surface" };
<* Device extensions a Renderer that presents needs. *>
const ZString[1] PRESENT_DEVICE_EXTENSIONS = { "VK_KHR_swapchain" };
<* The format of swapchain images, and so of the Renderer that draws windows; every desktop driver offers it. *>
const int PRESENT_FORMAT = vk::FORMAT_B8G8R8A8_UNORM;

<*
 The swapchain of one window surface, with a framebuffer per image. Made again when the window's size changes or the
 surface says it is out of date.
*>
struct Swapchain {
	Renderer* renderer;
	VkSurfaceKHR surface;
	VkSwapchainKHR swapchain;
	VkExtent2D extent;
	VkFlags composite_alpha;
	bool stale; // make it again before the next frame
	uint count;
	VkImage[MAX_SWAPCHAIN_IMAGES] images; // owned by the swapchain
	VkImageView[MAX_SWAPCHAIN_IMAGES] views;
	VkFramebuffer[MAX_SWAPCHAIN_IMAGES] framebuffers;
	VkSemaphore[MAX_SWAPCHAIN_IMAGES] rendered; // signaled when the frame drawn into each image is done
	VkSemaphore acquired; // signaled when the acquired image can be drawn into
}

<*
 Set up presentation of `surface`, which the swapchain then owns, with `renderer`, set up with the presentation
 extensions and PRESENT_FORMAT. With `transparent`, the compositor blends the window with what is behind it where the
 surface allows. Fails, after logging why, when the renderer's queue cannot present to it; call `free` either way.
*>
fn Swapchain*? Swapchain.init(&self, Renderer* renderer, VkSurfaceKHR surface, bool transparent) {
	*self = { .renderer = renderer, .surface = surface, .stale = true };
	VkBool32 supported;
	check(
		vk::get_physical_device_surface_support(renderer.physical_device, renderer.queue_family, surface, &supported),
		"vkGetPhysicalDeviceSurfaceSupportKHR"
	)!;
	if (!supported) {
		logging::error("the drawing queue cannot present to this window");
		return VULKAN_FAILED~;
	}
	check_format(self)!;

	VkSurfaceCapabilitiesKHR caps;
	check(
		vk::get_physical_device_surface_capabilities(renderer.physical_device, surface, &caps),
		"vkGetPhysicalDeviceSurfaceCapabilitiesKHR"
	)!;
	self.composite_alpha = composite_alpha(caps.supported_composite_alpha, transparent);
	VkSemaphoreCreateInfo info = { .s_type = vk::STRUCTURE_TYPE_SEMAPHORE_CREATE_INFO };
	check(vk::create_semaphore(renderer.device, &info, null, &self.acquired), "vkCreateSemaphore")!;
	return self;
}

// Fails unless the surface offers PRESENT_FORMAT, the format the renderer's pipelines draw.
fn void? check_format(Swapchain* self) @private {
	VkSurfaceFormatKHR[32] formats;
	uint count = formats.len;
	VkPhysicalDevice gpu = self.renderer.physical_device;
	vk::get_physical_device_surface_formats(gpu, self.surface, &count, &formats);
	for (uint i = 0; i < count; i++) {
		if (formats[i].format == PRESENT_FORMAT && formats[i].color_space == vk::COLOR_SPACE_SRGB_NONLINEAR_KHR) return;
	}
	logging::error("the window surface does not offer B8G8R8A8_UNORM among %d formats", count);
	return VULKAN_FAILED~;
}

// Premultiplied blending for transparent windows where offered, else opaque, else what the surface supports.
fn VkFlags composite_alpha(VkFlags supported, bool transparent) @private {
	if (transparent
		&& supported & vk::COMPOSITE_ALPHA_PRE_MULTIPLIED_KHR) return vk::COMPOSITE_ALPHA_PRE_MULTIPLIED_KHR;
	if (supported & vk::COMPOSITE_ALPHA_OPAQUE_KHR) return vk::COMPOSITE_ALPHA_OPAQUE_KHR;
	if (supported & vk::COMPOSITE_ALPHA_INHERIT_KHR) return vk::COMPOSITE_ALPHA_INHERIT_KHR;
	return supported & vk::COMPOSITE_ALPHA_PRE_MULTIPLIED_KHR ?: vk::COMPOSITE_ALPHA_POST_MULTIPLIED_KHR;
}

<* Wait for the GPU, then release the swapchain, its images' views and framebuffers, the semaphores and the surface. *>
fn void Swapchain.free(&self) {
	Renderer* r = self.renderer;
	if (!r) return;
	if (r.device) {
		vk::device_wait_idle(r.device);
		release_images(self);
		if (self.swapchain) vk::destroy_swapchain(r.device, self.swapchain, null);
		if (self.acquired) vk::destroy_semaphore(r.device, self.acquired, null);
	}
	if (self.surface && r.instance) vk::destroy_surface(r.instance, self.surface, null);
	*self = { };
}

fn void release_images(Swapchain* self) @private {
	VkDevice device = self.renderer.device;
	for (uint i = 0; i < self.count; i++) {
		if (self.framebuffers[i]) vk::destroy_framebuffer(device, self.framebuffers[i], null);
		if (self.views[i]) vk::destroy_image_view(device, self.views[i], null);
		if (self.rendered[i]) vk::destroy_semaphore(device, self.rendered[i], null);
	}
	self.framebuffers = { };
	self.views = { };
	self.rendered = { };
	self.count = 0;
}

<*
 Draw `quads` on a clear of `clear` into the next image and present it. `width` x `height` is the window's size in
 physical pixels, `size` in logical pixels, `scale` the pixel density; the rest is as `Renderer.draw` takes it. Skips
 the frame, with a warning, when the swapchain cannot be made or presenting fails; skips it silently while the window
 has no area.
*>
fn void Swapchain.draw(
	&self,
	uint width,
	uint height,
	Color clear,
	Quad[] quads,
	float[<2>] size,
	float scale,
	text::Atlas* glyphs = null,
	Images* images = null,
	ShaderSource[] shaders = { },
	ExternalTexture[] external_textures = { }
) {
	if (catch err = present(
		self,
		width,
		height,
		clear,
		quads,
		size,
		scale,
		glyphs,
		images,
		shaders,
		external_textures
	)) {
		logging::warn("the frame is skipped: %s", err);
	}
}

fn void? present(
	Swapchain* self,
	uint width,
	uint height,
	Color clear,
	Quad[] quads,
	float[<2>] size,
	float scale,
	text::Atlas* glyphs,
	Images* images,
	ShaderSource[] shaders,
	ExternalTexture[] external_textures
) @private {
	if (!width || !height) return;
	Renderer* r = self.renderer;
	// the last frame waited for `acquired`, so it can be signaled again once that frame is done
	r.wait()!;
	if (self.stale || self.extent.width != width || self.extent.height != height) rebuild(self, width, height)!;
	if (!self.extent.width || !self.extent.height) return;

	uint index;
	VkResult result = vk::acquire_next_image(r.device, self.swapchain, ulong::max, self.acquired, 0, &index);
	if (result == vk::ERROR_OUT_OF_DATE_KHR) {
		self.stale = true;
		return;
	}
	if (result != vk::SUBOPTIMAL_KHR) check(result, "vkAcquireNextImageKHR")!;

	r.begin()!;
	r.draw(
		self.framebuffers[index],
		self.extent.width,
		self.extent.height,
		clear,
		quads,
		size,
		scale,
		glyphs,
		images,
		shaders,
		external_textures
	);
	r.submit(self.acquired, self.rendered[index])!;
	VkPresentInfoKHR info = {
		.s_type = vk::STRUCTURE_TYPE_PRESENT_INFO_KHR,
		.wait_semaphore_count = 1,
		.wait_semaphores = &self.rendered[index],
		.swapchain_count = 1,
		.swapchains = &self.swapchain,
		.image_indices = &index
	};
	result = vk::queue_present(r.queue, &info);
	if (result == vk::ERROR_OUT_OF_DATE_KHR || result == vk::SUBOPTIMAL_KHR) {
		self.stale = true;
		return;
	}
	check(result, "vkQueuePresentKHR")!;
}

// Make the swapchain again for a window of `width` x `height` physical pixels, replacing the old one.
fn void? rebuild(Swapchain* self, uint width, uint height) @private {
	Renderer* r = self.renderer;
	VkSurfaceCapabilitiesKHR caps;
	check(
		vk::get_physical_device_surface_capabilities(r.physical_device, self.surface, &caps),
		"vkGetPhysicalDeviceSurfaceCapabilitiesKHR"
	)!;
	VkExtent2D extent = caps.current_extent;
	if (extent.width == uint::max) {
		extent = {
			math::clamp(width, caps.min_image_extent.width, caps.max_image_extent.width),
			math::clamp(height, caps.min_image_extent.height, caps.max_image_extent.height)
		};
	}
	if (!extent.width || !extent.height) {
		self.extent = extent;
		return;
	}
	uint wanted = caps.min_image_count + 1;
	if (caps.max_image_count && wanted > caps.max_image_count) wanted = caps.max_image_count;

	VkSwapchainCreateInfoKHR info = {
		.s_type = vk::STRUCTURE_TYPE_SWAPCHAIN_CREATE_INFO_KHR,
		.surface = self.surface,
		.min_image_count = wanted,
		.image_format = PRESENT_FORMAT,
		.image_color_space = vk::COLOR_SPACE_SRGB_NONLINEAR_KHR,
		.image_extent = extent,
		.image_array_layers = 1,
		.image_usage = vk::IMAGE_USAGE_COLOR_ATTACHMENT,
		.image_sharing_mode = vk::SHARING_MODE_EXCLUSIVE,
		.pre_transform = caps.current_transform,
		.composite_alpha = self.composite_alpha,
		.present_mode = vk::PRESENT_MODE_FIFO_KHR,
		.clipped = 1,
		.old_swapchain = self.swapchain
	};
	VkSwapchainKHR swapchain;
	VkResult result = vk::create_swapchain(r.device, &info, null, &swapchain);
	// the old swapchain is retired either way; its images may still be presenting
	vk::device_wait_idle(r.device);
	release_images(self);
	if (self.swapchain) vk::destroy_swapchain(r.device, self.swapchain, null);
	self.swapchain = 0;
	// stale until every step succeeded, so a failed rebuild is tried again next frame
	self.stale = true;
	check(result, "vkCreateSwapchainKHR")!;
	self.swapchain = swapchain;
	self.extent = extent;
	create_framebuffers(self)!;
	self.stale = false;
	logging::debug("swapchain of %d images at %dx%d", self.count, extent.width, extent.height);
}

fn void? create_framebuffers(Swapchain* self) @private {
	Renderer* r = self.renderer;
	uint count;
	check(vk::get_swapchain_images(r.device, self.swapchain, &count, null), "vkGetSwapchainImagesKHR")!;
	if (count > MAX_SWAPCHAIN_IMAGES) {
		logging::error("the swapchain has %d images, more than the %d qbui keeps", count, MAX_SWAPCHAIN_IMAGES);
		return VULKAN_FAILED~;
	}
	check(vk::get_swapchain_images(r.device, self.swapchain, &count, &self.images), "vkGetSwapchainImagesKHR")!;
	VkSemaphoreCreateInfo semaphore = { .s_type = vk::STRUCTURE_TYPE_SEMAPHORE_CREATE_INFO };
	for (uint i = 0; i < count; i++) {
		self.count = i + 1;
		VkImageViewCreateInfo view = {
			.s_type = vk::STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO,
			.image = self.images[i],
			.view_type = vk::IMAGE_VIEW_TYPE_2D,
			.format = PRESENT_FORMAT,
			.subresource_range = { vk::IMAGE_ASPECT_COLOR, 0, 1, 0, 1 }
		};
		check(vk::create_image_view(r.device, &view, null, &self.views[i]), "vkCreateImageView")!;
		VkFramebufferCreateInfo framebuffer = {
			.s_type = vk::STRUCTURE_TYPE_FRAMEBUFFER_CREATE_INFO,
			.render_pass = r.render_pass,
			.attachment_count = 1,
			.attachments = &self.views[i],
			.width = self.extent.width,
			.height = self.extent.height,
			.layers = 1
		};
		check(vk::create_framebuffer(r.device, &framebuffer, null, &self.framebuffers[i]), "vkCreateFramebuffer")!;
		check(vk::create_semaphore(r.device, &semaphore, null, &self.rendered[i]), "vkCreateSemaphore")!;
	}
}
