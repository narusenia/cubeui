// Draws quads with Vulkan into a framebuffer; shared by the windows of the Linux and Windows backends and by headless
// rendering. One frame is in flight at a time: `begin` waits for the last one, so buffers and atlas images can be
// replaced in place.
module qbui_vulkan;
import qbui, text, std::math, std::collections::list, qbui_vulkan::vk, qbui_vulkan::shaders, qbui_vulkan::logging;

// c3fmt off: c3fmt 0.3.4 does not know `excuse` and indents it
<* A Vulkan call failed; what and why were logged. *>
excuse VULKAN_FAILED;
// c3fmt on

<*
 A Vulkan device made by the app, for the renderer to draw on instead of making its own: what
 `App.set_external_gpu`'s `device` points to on Windows and Linux. The instance must have the extensions the windows
 need (VK_KHR_surface and the platform's surface extension) and API version 1.1, and the device VK_KHR_swapchain;
 `queue` is a queue of family `queue_family` that draws and presents. The app keeps all of it alive until the App is
 freed, and submits work qbui samples (external textures) to the same queue before the frame.
*>
struct ExternalGpu {
	VkInstance instance;
	VkPhysicalDevice physical_device;
	VkDevice device;
	VkQueue queue;
	uint queue_family;
}

<*
 Draws quads on one Vulkan device; owns its pipelines, atlas images and buffers, which `free` releases, and the device
 and instance unless they came from an `ExternalGpu`.
*>
struct Renderer {
	VkInstance instance;
	VkPhysicalDevice physical_device;
	VkPhysicalDeviceMemoryProperties memory_properties;
	VkDevice device;
	VkQueue queue;
	uint queue_family;
	bool borrowed; // the instance and device are an ExternalGpu's
	VkCommandPool command_pool;
	VkCommandBuffer cmd;
	VkFence fence; // signaled when the last frame's commands completed
	int format; // of the targets
	VkRenderPass render_pass;
	VkSampler sampler;
	VkDescriptorSetLayout set_layout;
	VkPipelineLayout pipeline_layout;
	VkDescriptorPool descriptor_pool;
	VkDescriptorSet set;
	VkRenderPass layer_pass; // into an effect's content texture, left ready for sampling
	Layer[LAYERS] layers; // the content textures of the frame's effects, in the order they come
	ulong layers_made; // content textures made so far, for tests: they are made again only when their size changes
	VkDescriptorSet[EXTERNALS] external_sets; // the main uniforms with an external texture as content
	VkPipeline pipeline;
	List{CustomPipeline} custom; // by place in the shaders `draw` gets
	Sheet glyphs; // coverage, one byte per pixel
	Sheet images; // RGBA
	Buffer quads;
	Buffer uniforms;
}

<* Effects drawn in one frame; the content of those past it is drawn without them. *>
const int LAYERS = 4;
<* External textures drawn in one frame; those past it are not drawn. *>
const int EXTERNALS = 4;
// uniforms of the main pass and of each effect's content, each at an offset every device accepts
const VkDeviceSize UNIFORM_STRIDE @private = 256;

<*
 A texture an effect's content is drawn into, as large as the effect in physical pixels, with the descriptor sets
 that draw into it (`draw_set`: its uniforms) and that read it (`read_set`: the main uniforms and it as content).
*>
struct Layer {
	VkImage image;
	VkDeviceMemory memory;
	VkImageView view;
	VkFramebuffer framebuffer;
	uint width, height;
	VkDescriptorSet draw_set;
	VkDescriptorSet read_set;
}

<* The pipeline of a custom shader, made when a quad first uses it; 0 after it failed. *>
struct CustomPipeline {
	VkPipeline pipeline;
	bool tried;
}

<* A host-visible, coherent buffer, mapped for its whole life. *>
struct Buffer {
	VkBuffer buffer;
	VkDeviceMemory memory;
	void* mapped;
	VkDeviceSize size;
}

<* An atlas image and the staging buffer it was last uploaded from; no image until the first upload. *>
struct Sheet {
	VkImage image;
	VkDeviceMemory memory;
	VkImageView view;
	uint width, height;
	int format;
	uint pixel_bytes;
	Buffer staging;
}

<* Uniforms of the quad shader; matches `Viewport` in quad.slang. *>
struct Viewport {
	float[2] size;
	float scale;
	float unused;
	float[2] origin;
	float[2] unused2;
}

<*
 Create a Vulkan instance with `instance_extensions`, a device with `device_extensions` on the first GPU that draws,
 and the pipeline for targets of `format` that a frame leaves in `final_layout`. Returns `self`; when Vulkan is missing
 or refuses, logs why and fails. Call `free` either way.
*>
fn Renderer*? Renderer.init(
	&self,
	int format,
	int final_layout,
	ZString[] instance_extensions = { },
	ZString[] device_extensions = { },
	ExternalGpu* external = null
) {
	self.format = format;
	self.glyphs = { .format = vk::FORMAT_R8_UNORM, .pixel_bytes = 1 };
	self.images = { .format = vk::FORMAT_R8G8B8A8_UNORM, .pixel_bytes = 4 };
	if (external) {
		adopt_device(self, external)!;
	} else {
		create_device(self, instance_extensions, device_extensions)!;
	}
	create_commands(self)!;
	self.render_pass = create_render_pass(self, final_layout)!;
	self.layer_pass = create_render_pass(self, vk::IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL)!;
	create_descriptors(self)!;
	self.pipeline = create_pipeline(self, shaders::QUAD_VERT[..], shaders::QUAD_FRAG[..])!;
	self.uniforms.ensure(self, UNIFORM_STRIDE * (1 + LAYERS), vk::BUFFER_USAGE_UNIFORM_BUFFER)!;
	return self;
}

<* Wait for the GPU, then release what the renderer created, the device and instance included. *>
fn void Renderer.free(&self) {
	if (self.device) {
		vk::device_wait_idle(self.device);
		self.glyphs.free(self);
		self.images.free(self);
		self.quads.free(self);
		self.uniforms.free(self);
		foreach (&layer : self.layers) free_layer(self, layer);
		if (self.layer_pass) vk::destroy_render_pass(self.device, self.layer_pass, null);
		foreach (c : self.custom) if (c.pipeline) vk::destroy_pipeline(self.device, c.pipeline, null);
		if (self.pipeline) vk::destroy_pipeline(self.device, self.pipeline, null);
		if (self.descriptor_pool) vk::destroy_descriptor_pool(self.device, self.descriptor_pool, null);
		if (self.pipeline_layout) vk::destroy_pipeline_layout(self.device, self.pipeline_layout, null);
		if (self.set_layout) vk::destroy_descriptor_set_layout(self.device, self.set_layout, null);
		if (self.sampler) vk::destroy_sampler(self.device, self.sampler, null);
		if (self.render_pass) vk::destroy_render_pass(self.device, self.render_pass, null);
		if (self.fence) vk::destroy_fence(self.device, self.fence, null);
		if (self.command_pool) vk::destroy_command_pool(self.device, self.command_pool, null);
		if (!self.borrowed) vk::destroy_device(self.device, null);
	}
	self.custom.free();
	// null when loading the instance functions failed
	if (self.instance && vk::destroy_instance && !self.borrowed) vk::destroy_instance(self.instance, null);
	*self = { };
}

<* Wait until the last frame completed, then start recording the next one; returns its command buffer. *>
fn VkCommandBuffer? Renderer.begin(&self) {
	check(vk::wait_for_fences(self.device, 1, &self.fence, 1, ulong::max), "vkWaitForFences")!;
	VkCommandBufferBeginInfo begin = {
		.s_type = vk::STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO,
		.flags = vk::COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT
	};
	check(vk::begin_command_buffer(self.cmd, &begin), "vkBeginCommandBuffer")!;
	return self.cmd;
}

<*
 Finish the frame's commands and submit them, waiting for `wait` (0: none) at the color output and signaling `signal`
 (0: none) and the fence when they complete.
*>
fn void? Renderer.submit(&self, VkSemaphore wait = 0, VkSemaphore signal = 0) {
	check(vk::end_command_buffer(self.cmd), "vkEndCommandBuffer")!;
	VkFlags stage = vk::PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT;
	VkSubmitInfo submit = {
		.s_type = vk::STRUCTURE_TYPE_SUBMIT_INFO,
		.wait_semaphore_count = wait ? 1 : 0,
		.wait_semaphores = &wait,
		.wait_dst_stage_mask = &stage,
		.command_buffer_count = 1,
		.command_buffers = &self.cmd,
		.signal_semaphore_count = signal ? 1 : 0,
		.signal_semaphores = &signal
	};
	// reset only now: a frame that failed before this leaves the fence signaled, so the next wait returns
	check(vk::reset_fences(self.device, 1, &self.fence), "vkResetFences")!;
	check(vk::queue_submit(self.queue, 1, &submit, self.fence), "vkQueueSubmit")!;
}

<* Wait until the submitted frame completed. *>
fn void? Renderer.wait(&self) {
	check(vk::wait_for_fences(self.device, 1, &self.fence, 1, ulong::max), "vkWaitForFences")!;
}

<*
 Record, between `begin` and `submit`, a pass that clears `framebuffer` (`width` x `height` physical pixels) and draws
 `quads`; `size` is the logical size, `scale` the pixel density. Glyph quads sample `glyphs` and image quads `images`,
 each uploaded first when it changed.
*>
fn void Renderer.draw(
	&self,
	VkFramebuffer framebuffer,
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
	if (!upload_atlases(self, glyphs, images)) {
		logging::warn("uploading an atlas failed; the frame is drawn empty");
		quads = { };
	}
	if (quads.len) {
		if (catch self.quads.ensure(self, (VkDeviceSize)quads.len * Quad::size, vk::BUFFER_USAGE_VERTEX_BUFFER)) {
			logging::warn("no buffer for %d quads; the frame is drawn empty", quads.len);
			quads = { };
		}
	}
	if (quads.len) {
		mem::copy(self.quads.mapped, quads.ptr, (sz)quads.len * Quad::size);
		set_uniforms(self, 0, { { size.x, size.y }, scale, 0, { 0, 0 }, { 0, 0 } });
		write_descriptors(self, self.set, 0);
		foreach (i, tex : external_textures) {
			if (i >= EXTERNALS) break;
			if (tex.handle) write_descriptors(self, self.external_sets[i], 0, (VkImageView)(uptr)tex.handle);
		}
	}

	// effects read their content, so it is drawn first, each into its own texture
	int layer = 0;
	for (sz i = 0; i < quads.len; i++) {
		if (!qbui::is_layer_start(&quads[i])) continue;
		sz end = qbui::layer_end(quads, i);
		if (layer < LAYERS) draw_layer(self, quads, i, end, layer, scale, shaders);
		layer++;
		i = end;
	}

	VkClearValue clear_value = { qbui::to_float(clear) };
	VkRenderPassBeginInfo pass = {
		.s_type = vk::STRUCTURE_TYPE_RENDER_PASS_BEGIN_INFO,
		.render_pass = self.render_pass,
		.framebuffer = framebuffer,
		.render_area = { .extent = { width, height } },
		.clear_value_count = 1,
		.clear_values = &clear_value
	};
	vk::cmd_begin_render_pass(self.cmd, &pass, vk::SUBPASS_CONTENTS_INLINE);
	if (quads.len) {
		bind(self, self.set, width, height);
		layer = 0;
		for (sz start = 0; start < quads.len;) {
			if (qbui::is_layer_start(&quads[start])) {
				sz end = qbui::layer_end(quads, start);
				if (layer < LAYERS && end < quads.len && self.layers[layer].image) {
					bind(self, self.layers[layer].read_set, width, height);
					draw_run(self, quads, end, end + 1, shaders);
					bind(self, self.set, width, height);
				} else {
					// no image for it: the content shows without the effect
					for (sz i = start + 1; i < end;) {
						sz run_end = qbui::shader_run_end(quads, i, end);
						draw_run(self, quads, i, run_end, shaders);
						i = run_end;
					}
				}
				layer++;
				start = end + 1;
				continue;
			}
			if (qbui::is_external_texture(&quads[start])) {
				sz idx = qbui::external_texture_index(&quads[start]);
				if (idx < EXTERNALS && idx < external_textures.len && external_textures[idx].handle) {
					bind(self, self.external_sets[idx], width, height);
					draw_run(self, quads, start, start + 1, shaders);
					bind(self, self.set, width, height);
				}
				start++;
				continue;
			}
			sz end = qbui::shader_run_end(quads, start);
			draw_run(self, quads, start, end, shaders);
			start = end;
		}
	}
	vk::cmd_end_render_pass(self.cmd);
}

fn void set_uniforms(Renderer* self, VkDeviceSize slot, Viewport viewport) @private {
	mem::copy((char*)self.uniforms.mapped + slot * UNIFORM_STRIDE, &viewport, Viewport::size);
}

// Set the viewport and scissor for a `width` x `height` target and bind the quads and `set`.
fn void bind(Renderer* self, VkDescriptorSet set, uint width, uint height) @private {
	// a negative height flips y, so the shaders' Metal convention (y up in clip space) holds
	VkViewport viewport = { 0, (float)height, (float)width, -(float)height, 0, 1 };
	VkRect2D scissor = { .extent = { width, height } };
	VkDeviceSize offset = 0;
	vk::cmd_set_viewport(self.cmd, 0, 1, &viewport);
	vk::cmd_set_scissor(self.cmd, 0, 1, &scissor);
	vk::cmd_bind_vertex_buffers(self.cmd, 0, 1, &self.quads.buffer, &offset);
	vk::cmd_bind_descriptor_sets(self.cmd, vk::PIPELINE_BIND_POINT_GRAPHICS, self.pipeline_layout, 0, 1, &set, 0, null);
}

// Draw quads [start, end), which use one shader.
fn void draw_run(Renderer* self, Quad[] quads, sz start, sz end, ShaderSource[] shaders) @private {
	VkPipeline run = self.pipeline_for(qbui::quad_shader(&quads[start]), shaders);
	if (!run) return;
	vk::cmd_bind_pipeline(self.cmd, vk::PIPELINE_BIND_POINT_GRAPHICS, run);
	vk::cmd_draw(self.cmd, 4, (uint)(end - start), 0, (uint)start);
}

// Record a pass drawing the content of the effect whose marker is at `start` and whose quad is at `end` into layer
// `index`, transparent around it; its texture is made again only when the effect's size in physical pixels changes.
fn void draw_layer(
	Renderer* self,
	Quad[] quads,
	sz start,
	sz end,
	int index,
	float scale,
	ShaderSource[] shaders
) @private {
	Layer* layer = &self.layers[index];
	float[4] b = quads[start].bounds;
	uint width = (uint)math::max(1f, math::ceil(b[2] * scale));
	uint height = (uint)math::max(1f, math::ceil(b[3] * scale));
	if (!layer.image || layer.width != width || layer.height != height) {
		free_layer(self, layer);
		if (catch make_layer(self, layer, width, height)) {
			free_layer(self, layer);
			logging::warn("no texture for an effect of %dx%d; it is not drawn", width, height);
			return;
		}
		self.layers_made++;
	}
	// the content fills the whole texture, rounded up to pixels, as the effect reads it from 0 to 1
	set_uniforms(self, (VkDeviceSize)(1 + index), { { b[2], b[3] }, scale, 0, { b[0], b[1] }, { 0, 0 } });
	write_descriptors(self, layer.draw_set, (VkDeviceSize)(1 + index));
	write_descriptors(self, layer.read_set, 0, layer.view);

	VkClearValue clear_value = { { 0, 0, 0, 0 } };
	VkRenderPassBeginInfo pass = {
		.s_type = vk::STRUCTURE_TYPE_RENDER_PASS_BEGIN_INFO,
		.render_pass = self.layer_pass,
		.framebuffer = layer.framebuffer,
		.render_area = { .extent = { width, height } },
		.clear_value_count = 1,
		.clear_values = &clear_value
	};
	vk::cmd_begin_render_pass(self.cmd, &pass, vk::SUBPASS_CONTENTS_INLINE);
	bind(self, layer.draw_set, width, height);
	for (sz i = start + 1; i < end;) {
		sz run_end = qbui::shader_run_end(quads, i, end);
		draw_run(self, quads, i, run_end, shaders);
		i = run_end;
	}
	vk::cmd_end_render_pass(self.cmd);
}

// The image, view and framebuffer of a `width` x `height` layer; its descriptor sets stay.
fn void? make_layer(Renderer* self, Layer* layer, uint width, uint height) @private {
	self.create_image(
		width,
		height,
		self.format,
		vk::IMAGE_USAGE_COLOR_ATTACHMENT | vk::IMAGE_USAGE_SAMPLED,
		&layer.image,
		&layer.memory,
		&layer.view
	)!;
	VkFramebufferCreateInfo info = {
		.s_type = vk::STRUCTURE_TYPE_FRAMEBUFFER_CREATE_INFO,
		.render_pass = self.layer_pass,
		.attachment_count = 1,
		.attachments = &layer.view,
		.width = width,
		.height = height,
		.layers = 1
	};
	check(vk::create_framebuffer(self.device, &info, null, &layer.framebuffer), "vkCreateFramebuffer")!;
	layer.width = width;
	layer.height = height;
}

fn void free_layer(Renderer* self, Layer* layer) @private {
	if (layer.framebuffer) vk::destroy_framebuffer(self.device, layer.framebuffer, null);
	if (layer.view) vk::destroy_image_view(self.device, layer.view, null);
	if (layer.image) vk::destroy_image(self.device, layer.image, null);
	if (layer.memory) vk::free_memory(self.device, layer.memory, null);
	layer.framebuffer = 0;
	layer.view = 0;
	layer.image = 0;
	layer.memory = 0;
	layer.width = layer.height = 0;
}

// Record uploads of the atlases that changed, and of empty ones where there is no image yet; false when one failed.
fn bool upload_atlases(Renderer* self, text::Atlas* glyphs, Images* images) @private {
	char[16] empty;
	if (glyphs) {
		if (!self.glyphs.update(self, glyphs)) return false;
	} else if (!self.glyphs.image) {
		if (catch self.glyphs.upload(self, 2, 2, &empty)) return false;
	}
	if (images) {
		if (!self.images.update(self, images)) return false;
	} else if (!self.images.image) {
		if (catch self.images.upload(self, 2, 2, &empty)) return false;
	}
	return true;
}

// Point `set` at the uniforms in slot `slot`, the atlases, and `content` as the content texture (the image atlas
// stands in where nothing reads it).
fn void write_descriptors(Renderer* self, VkDescriptorSet set, VkDeviceSize slot, VkImageView content = 0) @private {
	VkDescriptorBufferInfo uniforms = { self.uniforms.buffer, slot * UNIFORM_STRIDE, Viewport::size };
	VkDescriptorImageInfo glyphs = {
		.image_view = self.glyphs.view,
		.image_layout = vk::IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL
	};
	VkDescriptorImageInfo images = {
		.image_view = self.images.view,
		.image_layout = vk::IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL
	};
	VkDescriptorImageInfo layer = {
		.image_view = content ?: self.images.view,
		.image_layout = vk::IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL
	};
	VkDescriptorImageInfo sampler = { .sampler = self.sampler };
	VkWriteDescriptorSet[7] writes;
	writes[0] = write(set, 0, vk::DESCRIPTOR_TYPE_UNIFORM_BUFFER, buffer: &uniforms);
	writes[1] = write(set, 1, vk::DESCRIPTOR_TYPE_SAMPLED_IMAGE, &glyphs);
	writes[2] = write(set, 2, vk::DESCRIPTOR_TYPE_SAMPLER, &sampler);
	writes[3] = write(set, 3, vk::DESCRIPTOR_TYPE_SAMPLED_IMAGE, &images);
	writes[4] = write(set, 4, vk::DESCRIPTOR_TYPE_SAMPLER, &sampler);
	writes[5] = write(set, 5, vk::DESCRIPTOR_TYPE_SAMPLED_IMAGE, &layer);
	writes[6] = write(set, 6, vk::DESCRIPTOR_TYPE_SAMPLER, &sampler);
	vk::update_descriptor_sets(self.device, 7, &writes, 0, null);
}

fn VkWriteDescriptorSet write(
	VkDescriptorSet set,
	uint binding,
	int type,
	VkDescriptorImageInfo* image = null,
	VkDescriptorBufferInfo* buffer = null
) @private {
	return {
		.s_type = vk::STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET,
		.dst_set = set,
		.dst_binding = binding,
		.descriptor_count = 1,
		.descriptor_type = type,
		.image_info = image,
		.buffer_info = buffer
	};
}

<*
 The pipeline for quads of custom shader `shader` (-1: qbui's own), made from `shaders` on first use; 0, with a
 warning the first time, when it has no SPIR-V or Vulkan refuses it.
*>
fn VkPipeline Renderer.pipeline_for(&self, int shader, ShaderSource[] shaders) {
	if (shader < 0) return self.pipeline;
	if (shader >= shaders.len) return 0; // core never makes such a quad
	if (!self.custom.allocator) self.custom.init(mem);
	while (self.custom.len() <= shader) self.custom.push({ });
	CustomPipeline* c = &self.custom[shader];
	if (c.tried) return c.pipeline;
	c.tried = true;
	ShaderSource* source = &shaders[shader];
	if (source.vertex_spirv.len && source.fragment_spirv.len) {
		c.pipeline = create_pipeline(self, source.vertex_spirv, source.fragment_spirv) ?? 0;
	}
	if (!c.pipeline) logging::warn("custom shader %d has no usable SPIR-V; its elements are not drawn", shader);
	return c.pipeline;
}

fn void? create_device(Renderer* self, ZString[] instance_extensions, ZString[] device_extensions) @private {
	vk::load_loader()!;
	VkApplicationInfo app = {
		.s_type = vk::STRUCTURE_TYPE_APPLICATION_INFO,
		.engine_name = "qbui",
		.api_version = vk::API_VERSION_1_1
	};
	// On macOS the only driver is MoltenVK, which the loader lists only to instances that ask for portability drivers.
	List{ZString} instance_list;
	instance_list.tinit();
	instance_list.push_all(instance_extensions);
	VkFlags instance_flags = 0;
	if (env::DARWIN) {
		instance_list.push("VK_KHR_portability_enumeration");
		instance_flags = vk::INSTANCE_CREATE_ENUMERATE_PORTABILITY;
	}
	VkInstanceCreateInfo instance_info = {
		.s_type = vk::STRUCTURE_TYPE_INSTANCE_CREATE_INFO,
		.flags = instance_flags,
		.application_info = &app,
		.enabled_extension_count = (uint)instance_list.len(),
		.enabled_extension_names = instance_list.array_view().ptr
	};
	check(vk::create_instance(&instance_info, null, &self.instance), "vkCreateInstance")!;
	vk::load_functions(self.instance)!;

	pick_physical_device(self)!;
	vk::get_physical_device_memory_properties(self.physical_device, &self.memory_properties);
	float priority = 1;
	VkDeviceQueueCreateInfo queue_info = {
		.s_type = vk::STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO,
		.queue_family_index = self.queue_family,
		.queue_count = 1,
		.queue_priorities = &priority
	};
	// A portability driver must be told the app knows it is one.
	List{ZString} device_list;
	device_list.tinit();
	device_list.push_all(device_extensions);
	if (env::DARWIN) device_list.push("VK_KHR_portability_subset");
	VkDeviceCreateInfo device_info = {
		.s_type = vk::STRUCTURE_TYPE_DEVICE_CREATE_INFO,
		.queue_create_info_count = 1,
		.queue_create_infos = &queue_info,
		.enabled_extension_count = (uint)device_list.len(),
		.enabled_extension_names = device_list.array_view().ptr
	};
	check(vk::create_device(self.physical_device, &device_info, null, &self.device), "vkCreateDevice")!;
	vk::get_device_queue(self.device, self.queue_family, 0, &self.queue);
}

// Draw on the app's device: load the functions through its instance and keep both when the renderer is freed.
fn void? adopt_device(Renderer* self, ExternalGpu* external) @private {
	vk::load_loader()!;
	self.instance = external.instance;
	self.physical_device = external.physical_device;
	self.device = external.device;
	self.queue = external.queue;
	self.queue_family = external.queue_family;
	self.borrowed = true;
	vk::load_functions(self.instance)!;
	vk::get_physical_device_memory_properties(self.physical_device, &self.memory_properties);
}

// The first GPU, in the loader's order, with a queue family that draws.
fn void? pick_physical_device(Renderer* self) @private {
	VkPhysicalDevice[16] devices;
	uint count = devices.len;
	check(vk::enumerate_physical_devices(self.instance, &count, &devices), "vkEnumeratePhysicalDevices")!;
	for (uint i = 0; i < count; i++) {
		VkQueueFamilyProperties[16] families;
		uint family_count = families.len;
		vk::get_physical_device_queue_family_properties(devices[i], &family_count, &families);
		for (uint f = 0; f < family_count; f++) {
			if (!(families[f].queue_flags & vk::QUEUE_GRAPHICS)) continue;
			self.physical_device = devices[i];
			self.queue_family = f;
			VkPhysicalDeviceProperties properties;
			vk::get_physical_device_properties(devices[i], &properties);
			logging::info("drawing on %s", ((ZString)&properties.device_name).str_view());
			return;
		}
	}
	logging::error("no GPU that draws among %d", count);
	return VULKAN_FAILED~;
}

fn void? create_commands(Renderer* self) @private {
	VkCommandPoolCreateInfo pool = {
		.s_type = vk::STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO,
		.flags = vk::COMMAND_POOL_CREATE_RESET_COMMAND_BUFFER,
		.queue_family_index = self.queue_family
	};
	check(vk::create_command_pool(self.device, &pool, null, &self.command_pool), "vkCreateCommandPool")!;
	VkCommandBufferAllocateInfo allocate = {
		.s_type = vk::STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO,
		.command_pool = self.command_pool,
		.level = vk::COMMAND_BUFFER_LEVEL_PRIMARY,
		.command_buffer_count = 1
	};
	check(vk::allocate_command_buffers(self.device, &allocate, &self.cmd), "vkAllocateCommandBuffers")!;
	// signaled, so the first `begin` does not wait
	VkFenceCreateInfo fence = { .s_type = vk::STRUCTURE_TYPE_FENCE_CREATE_INFO, .flags = vk::FENCE_CREATE_SIGNALED };
	check(vk::create_fence(self.device, &fence, null, &self.fence), "vkCreateFence")!;
}

fn VkRenderPass? create_render_pass(Renderer* self, int final_layout) @private {
	VkAttachmentDescription attachment = {
		.format = self.format,
		.samples = vk::SAMPLE_COUNT_1,
		.load_op = vk::ATTACHMENT_LOAD_OP_CLEAR,
		.store_op = vk::ATTACHMENT_STORE_OP_STORE,
		.stencil_load_op = vk::ATTACHMENT_LOAD_OP_DONT_CARE,
		.stencil_store_op = vk::ATTACHMENT_STORE_OP_DONT_CARE,
		.initial_layout = vk::IMAGE_LAYOUT_UNDEFINED,
		.final_layout = final_layout
	};
	VkAttachmentReference color = { 0, vk::IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL };
	VkSubpassDescription subpass = {
		.pipeline_bind_point = vk::PIPELINE_BIND_POINT_GRAPHICS,
		.color_attachment_count = 1,
		.color_attachments = &color
	};
	// in: after the last read of the target (a copy, the presentation or an effect); out: before a copy or an
	// effect reads it
	VkSubpassDependency[2] dependencies = {
		{
			.src_subpass = vk::SUBPASS_EXTERNAL,
			.dst_subpass = 0,
			.src_stage_mask = vk::PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT | vk::PIPELINE_STAGE_TRANSFER
				| vk::PIPELINE_STAGE_FRAGMENT_SHADER,
			.dst_stage_mask = vk::PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT,
			.dst_access_mask = vk::ACCESS_COLOR_ATTACHMENT_WRITE
		},
		{
			.src_subpass = 0,
			.dst_subpass = vk::SUBPASS_EXTERNAL,
			.src_stage_mask = vk::PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT,
			.dst_stage_mask = vk::PIPELINE_STAGE_TRANSFER | vk::PIPELINE_STAGE_FRAGMENT_SHADER,
			.src_access_mask = vk::ACCESS_COLOR_ATTACHMENT_WRITE,
			.dst_access_mask = vk::ACCESS_TRANSFER_READ | vk::ACCESS_SHADER_READ
		}
	};
	VkRenderPassCreateInfo info = {
		.s_type = vk::STRUCTURE_TYPE_RENDER_PASS_CREATE_INFO,
		.attachment_count = 1,
		.attachments = &attachment,
		.subpass_count = 1,
		.subpasses = &subpass,
		.dependency_count = 2,
		.dependencies = &dependencies
	};
	VkRenderPass pass;
	check(vk::create_render_pass(self.device, &info, null, &pass), "vkCreateRenderPass")!;
	return pass;
}

// The sampler, and the descriptor sets: the bindings Slang gives Viewport, atlas, atlas_sampler, images,
// image_sampler, content_texture and content_sampler in tools/shaders/common.slang.
fn void? create_descriptors(Renderer* self) @private {
	VkSamplerCreateInfo sampler = {
		.s_type = vk::STRUCTURE_TYPE_SAMPLER_CREATE_INFO,
		.mag_filter = vk::FILTER_LINEAR,
		.min_filter = vk::FILTER_LINEAR,
		.mipmap_mode = vk::SAMPLER_MIPMAP_MODE_NEAREST,
		.address_mode_u = vk::SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE,
		.address_mode_v = vk::SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE,
		.address_mode_w = vk::SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE
	};
	check(vk::create_sampler(self.device, &sampler, null, &self.sampler), "vkCreateSampler")!;

	VkFlags both = vk::SHADER_STAGE_VERTEX | vk::SHADER_STAGE_FRAGMENT;
	VkDescriptorSetLayoutBinding[7] bindings = {
		{ 0, vk::DESCRIPTOR_TYPE_UNIFORM_BUFFER, 1, both, null },
		{ 1, vk::DESCRIPTOR_TYPE_SAMPLED_IMAGE, 1, vk::SHADER_STAGE_FRAGMENT, null },
		{ 2, vk::DESCRIPTOR_TYPE_SAMPLER, 1, vk::SHADER_STAGE_FRAGMENT, null },
		{ 3, vk::DESCRIPTOR_TYPE_SAMPLED_IMAGE, 1, vk::SHADER_STAGE_FRAGMENT, null },
		{ 4, vk::DESCRIPTOR_TYPE_SAMPLER, 1, vk::SHADER_STAGE_FRAGMENT, null },
		{ 5, vk::DESCRIPTOR_TYPE_SAMPLED_IMAGE, 1, vk::SHADER_STAGE_FRAGMENT, null },
		{ 6, vk::DESCRIPTOR_TYPE_SAMPLER, 1, vk::SHADER_STAGE_FRAGMENT, null }
	};
	VkDescriptorSetLayoutCreateInfo layout = {
		.s_type = vk::STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO,
		.binding_count = bindings.len,
		.bindings = &bindings
	};
	check(
		vk::create_descriptor_set_layout(self.device, &layout, null, &self.set_layout),
		"vkCreateDescriptorSetLayout"
	)!;
	VkPipelineLayoutCreateInfo pipeline_layout = {
		.s_type = vk::STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO,
		.set_layout_count = 1,
		.set_layouts = &self.set_layout
	};
	check(
		vk::create_pipeline_layout(self.device, &pipeline_layout, null, &self.pipeline_layout),
		"vkCreatePipelineLayout"
	)!;

	// the main set, the two sets of each effect and one for each external texture
	uint sets = 1 + 2 * LAYERS + EXTERNALS;
	VkDescriptorPoolSize[3] sizes = {
		{ vk::DESCRIPTOR_TYPE_UNIFORM_BUFFER, sets },
		{ vk::DESCRIPTOR_TYPE_SAMPLED_IMAGE, 3 * sets },
		{ vk::DESCRIPTOR_TYPE_SAMPLER, 3 * sets }
	};
	VkDescriptorPoolCreateInfo pool = {
		.s_type = vk::STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO,
		.max_sets = sets,
		.pool_size_count = sizes.len,
		.pool_sizes = &sizes
	};
	check(vk::create_descriptor_pool(self.device, &pool, null, &self.descriptor_pool), "vkCreateDescriptorPool")!;
	VkDescriptorSetAllocateInfo allocate = {
		.s_type = vk::STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO,
		.descriptor_pool = self.descriptor_pool,
		.descriptor_set_count = 1,
		.set_layouts = &self.set_layout
	};
	check(vk::allocate_descriptor_sets(self.device, &allocate, &self.set), "vkAllocateDescriptorSets")!;
	foreach (&layer : self.layers) {
		check(vk::allocate_descriptor_sets(self.device, &allocate, &layer.draw_set), "vkAllocateDescriptorSets")!;
		check(vk::allocate_descriptor_sets(self.device, &allocate, &layer.read_set), "vkAllocateDescriptorSets")!;
	}
	foreach (&set : self.external_sets) {
		check(vk::allocate_descriptor_sets(self.device, &allocate, set), "vkAllocateDescriptorSets")!;
	}
}

// A pipeline for one Quad per instance as a 4-vertex strip, blending straight alpha as the Metal renderer does.
fn VkPipeline? create_pipeline(Renderer* self, char[] vertex_spirv, char[] fragment_spirv) @private {
	VkShaderModule vertex = shader_module(self, vertex_spirv)!;
	defer vk::destroy_shader_module(self.device, vertex, null);
	VkShaderModule fragment = shader_module(self, fragment_spirv)!;
	defer vk::destroy_shader_module(self.device, fragment, null);

	VkPipelineShaderStageCreateInfo[2] stages = {
		{
			.s_type = vk::STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO,
			.stage = vk::SHADER_STAGE_VERTEX,
			.shader_module = vertex,
			.name = "main"
		},
		{
			.s_type = vk::STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO,
			.stage = vk::SHADER_STAGE_FRAGMENT,
			.shader_module = fragment,
			.name = "main"
		}
	};
	VkVertexInputBindingDescription binding = { 0, Quad::size, vk::VERTEX_INPUT_RATE_INSTANCE };
	// one float4 per Quad field, at the locations Slang gives them in field order
	VkVertexInputAttributeDescription[Quad::size / 16] attributes;
	foreach (uint i, &attribute : attributes) *attribute = { i, 0, vk::FORMAT_R32G32B32A32_SFLOAT, i * 16 };
	VkPipelineVertexInputStateCreateInfo vertex_input = {
		.s_type = vk::STRUCTURE_TYPE_PIPELINE_VERTEX_INPUT_STATE_CREATE_INFO,
		.vertex_binding_description_count = 1,
		.vertex_binding_descriptions = &binding,
		.vertex_attribute_description_count = attributes.len,
		.vertex_attribute_descriptions = &attributes
	};
	VkPipelineInputAssemblyStateCreateInfo input_assembly = {
		.s_type = vk::STRUCTURE_TYPE_PIPELINE_INPUT_ASSEMBLY_STATE_CREATE_INFO,
		.topology = vk::PRIMITIVE_TOPOLOGY_TRIANGLE_STRIP
	};
	VkPipelineViewportStateCreateInfo viewport = {
		.s_type = vk::STRUCTURE_TYPE_PIPELINE_VIEWPORT_STATE_CREATE_INFO,
		.viewport_count = 1,
		.scissor_count = 1
	};
	VkPipelineRasterizationStateCreateInfo rasterization = {
		.s_type = vk::STRUCTURE_TYPE_PIPELINE_RASTERIZATION_STATE_CREATE_INFO,
		.polygon_mode = vk::POLYGON_MODE_FILL,
		.line_width = 1
	};
	VkPipelineMultisampleStateCreateInfo multisample = {
		.s_type = vk::STRUCTURE_TYPE_PIPELINE_MULTISAMPLE_STATE_CREATE_INFO,
		.rasterization_samples = vk::SAMPLE_COUNT_1
	};
	VkPipelineColorBlendAttachmentState blend_attachment = {
		.blend_enable = 1,
		.src_color_blend_factor = vk::BLEND_FACTOR_SRC_ALPHA,
		.dst_color_blend_factor = vk::BLEND_FACTOR_ONE_MINUS_SRC_ALPHA,
		.color_blend_op = vk::BLEND_OP_ADD,
		.src_alpha_blend_factor = vk::BLEND_FACTOR_ONE,
		.dst_alpha_blend_factor = vk::BLEND_FACTOR_ONE_MINUS_SRC_ALPHA,
		.alpha_blend_op = vk::BLEND_OP_ADD,
		.color_write_mask = vk::COLOR_COMPONENT_RGBA
	};
	VkPipelineColorBlendStateCreateInfo blend = {
		.s_type = vk::STRUCTURE_TYPE_PIPELINE_COLOR_BLEND_STATE_CREATE_INFO,
		.attachment_count = 1,
		.attachments = &blend_attachment
	};
	int[2] dynamic_states = { vk::DYNAMIC_STATE_VIEWPORT, vk::DYNAMIC_STATE_SCISSOR };
	VkPipelineDynamicStateCreateInfo dynamic = {
		.s_type = vk::STRUCTURE_TYPE_PIPELINE_DYNAMIC_STATE_CREATE_INFO,
		.dynamic_state_count = 2,
		.dynamic_states = &dynamic_states
	};
	VkGraphicsPipelineCreateInfo info = {
		.s_type = vk::STRUCTURE_TYPE_GRAPHICS_PIPELINE_CREATE_INFO,
		.stage_count = 2,
		.stages = &stages,
		.vertex_input_state = &vertex_input,
		.input_assembly_state = &input_assembly,
		.viewport_state = &viewport,
		.rasterization_state = &rasterization,
		.multisample_state = &multisample,
		.color_blend_state = &blend,
		.dynamic_state = &dynamic,
		.layout = self.pipeline_layout,
		.render_pass = self.render_pass,
		.base_pipeline_index = -1
	};
	VkPipeline pipeline;
	check(vk::create_graphics_pipelines(self.device, 0, 1, &info, null, &pipeline), "vkCreateGraphicsPipelines")!;
	return pipeline;
}

fn VkShaderModule? shader_module(Renderer* self, char[] spirv) @private {
	// the bytes of a constant need not be aligned as Vulkan wants the words
	uint[] code = mem::new_array(uint, (spirv.len + 3) / 4);
	defer free(code);
	mem::copy(code.ptr, spirv.ptr, spirv.len);
	VkShaderModuleCreateInfo info = {
		.s_type = vk::STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO,
		.code_size = spirv.len,
		.code = code.ptr
	};
	VkShaderModule shader_module;
	check(vk::create_shader_module(self.device, &info, null, &shader_module), "vkCreateShaderModule")!;
	return shader_module;
}

<* Memory of a type in `type_bits` with `properties`, from the device's memory types. *>
fn VkDeviceMemory? Renderer.allocate(&self, VkMemoryRequirements* requirements, VkFlags properties) {
	VkPhysicalDeviceMemoryProperties* memory = &self.memory_properties;
	for (uint i = 0; i < memory.memory_type_count; i++) {
		if (!(requirements.memory_type_bits & (1u << i))) continue;
		if ((memory.memory_types[i].property_flags & properties) != properties) continue;
		VkMemoryAllocateInfo info = {
			.s_type = vk::STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO,
			.allocation_size = requirements.size,
			.memory_type_index = i
		};
		VkDeviceMemory allocated;
		check(vk::allocate_memory(self.device, &info, null, &allocated), "vkAllocateMemory")!;
		return allocated;
	}
	logging::error("no memory type with properties %d among %d", properties, memory.memory_type_count);
	return VULKAN_FAILED~;
}

<* Make the buffer hold at least `size` bytes for `usage`, replacing it when it is smaller; call between frames. *>
fn void? Buffer.ensure(&self, Renderer* r, VkDeviceSize size, VkFlags usage) {
	if (self.buffer && self.size >= size) return;
	self.free(r);
	// grow by doubling, so a growing list does not replace the buffer every frame
	VkDeviceSize capacity = 256;
	while (capacity < size) capacity *= 2;
	logging::debug("buffer of %d bytes for usage %d", capacity, usage);
	VkBufferCreateInfo info = {
		.s_type = vk::STRUCTURE_TYPE_BUFFER_CREATE_INFO,
		.size = capacity,
		.usage = usage,
		.sharing_mode = vk::SHARING_MODE_EXCLUSIVE
	};
	check(vk::create_buffer(r.device, &info, null, &self.buffer), "vkCreateBuffer")!;
	VkMemoryRequirements requirements;
	vk::get_buffer_memory_requirements(r.device, self.buffer, &requirements);
	self.memory = r.allocate(&requirements, vk::MEMORY_PROPERTY_HOST_VISIBLE | vk::MEMORY_PROPERTY_HOST_COHERENT)!;
	check(vk::bind_buffer_memory(r.device, self.buffer, self.memory, 0), "vkBindBufferMemory")!;
	check(vk::map_memory(r.device, self.memory, 0, vk::WHOLE_SIZE, 0, &self.mapped), "vkMapMemory")!;
	self.size = capacity;
}

<* Release the buffer and its memory. *>
fn void Buffer.free(&self, Renderer* r) {
	if (self.buffer) vk::destroy_buffer(r.device, self.buffer, null);
	if (self.memory) vk::free_memory(r.device, self.memory, null);
	*self = { };
}

<* Release the image, its memory and its staging buffer. *>
fn void Sheet.free(&self, Renderer* r) {
	release_image(self, r);
	self.staging.free(r);
}

fn void release_image(Sheet* self, Renderer* r) @private {
	if (self.view) vk::destroy_image_view(r.device, self.view, null);
	if (self.image) vk::destroy_image(r.device, self.image, null);
	if (self.memory) vk::free_memory(r.device, self.memory, null);
	self.view = 0;
	self.image = 0;
	self.memory = 0;
	self.width = self.height = 0;
}

<*
 Record into the frame's commands a copy of `atlas` (anything with `pixels`, `width`, `height` and `dirty`) when its
 size changed or it is dirty, and clear `dirty`. False when Vulkan refused.
*>
macro bool Sheet.update(&self, Renderer* r, atlas) {
	if (self.image && atlas.width == self.width && atlas.height == self.height && !atlas.dirty) return true;
	if (catch self.upload(r, atlas.width, atlas.height, atlas.pixels.ptr)) return false;
	atlas.dirty = false;
	return true;
}

<* Record into the frame's commands an upload of `pixels` as the whole image, made anew when the size changed. *>
fn void? Sheet.upload(&self, Renderer* r, uint width, uint height, char* pixels) {
	// staging first: an image made before a failed step would stay unwritten yet look ready
	sz bytes = (sz)width * height * self.pixel_bytes;
	self.staging.ensure(r, (VkDeviceSize)bytes, vk::BUFFER_USAGE_TRANSFER_SRC)!;
	if (!self.image || width != self.width || height != self.height) create_sheet_image(self, r, width, height)!;
	mem::copy(self.staging.mapped, pixels, bytes);

	// the whole image is written, so what it held before can be dropped
	transition(r.cmd, self.image, vk::IMAGE_LAYOUT_UNDEFINED, vk::IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL);
	VkBufferImageCopy region = {
		.image_subresource = { vk::IMAGE_ASPECT_COLOR, 0, 0, 1 },
		.image_extent = { width, height, 1 }
	};
	vk::cmd_copy_buffer_to_image(
		r.cmd,
		self.staging.buffer,
		self.image,
		vk::IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL,
		1,
		&region
	);
	transition(r.cmd, self.image, vk::IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, vk::IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL);
}

fn void? create_sheet_image(Sheet* self, Renderer* r, uint width, uint height) @private {
	release_image(self, r);
	if (catch err = r.create_image(
		width,
		height,
		self.format,
		vk::IMAGE_USAGE_TRANSFER_DST | vk::IMAGE_USAGE_SAMPLED,
		&self.image,
		&self.memory,
		&self.view
	)) {
		release_image(self, r);
		return err~;
	}
	self.width = width;
	self.height = height;
}

<* A device-local 2D image of `format` for `usage`, with its memory and a view; on failure the caller frees them. *>
fn void? Renderer.create_image(
	&self,
	uint width,
	uint height,
	int format,
	VkFlags usage,
	VkImage* image,
	VkDeviceMemory* memory,
	VkImageView* view
) {
	VkImageCreateInfo info = {
		.s_type = vk::STRUCTURE_TYPE_IMAGE_CREATE_INFO,
		.image_type = vk::IMAGE_TYPE_2D,
		.format = format,
		.extent = { width, height, 1 },
		.mip_levels = 1,
		.array_layers = 1,
		.samples = vk::SAMPLE_COUNT_1,
		.tiling = vk::IMAGE_TILING_OPTIMAL,
		.usage = usage,
		.sharing_mode = vk::SHARING_MODE_EXCLUSIVE,
		.initial_layout = vk::IMAGE_LAYOUT_UNDEFINED
	};
	check(vk::create_image(self.device, &info, null, image), "vkCreateImage")!;
	VkMemoryRequirements requirements;
	vk::get_image_memory_requirements(self.device, *image, &requirements);
	*memory = self.allocate(&requirements, vk::MEMORY_PROPERTY_DEVICE_LOCAL)!;
	check(vk::bind_image_memory(self.device, *image, *memory, 0), "vkBindImageMemory")!;
	VkImageViewCreateInfo view_info = {
		.s_type = vk::STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO,
		.image = *image,
		.view_type = vk::IMAGE_VIEW_TYPE_2D,
		.format = format,
		.subresource_range = { vk::IMAGE_ASPECT_COLOR, 0, 1, 0, 1 }
	};
	check(vk::create_image_view(self.device, &view_info, null, view), "vkCreateImageView")!;
}

// A barrier moving an atlas image between the layouts of an upload and of sampling.
fn void transition(VkCommandBuffer cmd, VkImage image, int old_layout, int new_layout) @private {
	bool to_transfer = new_layout == vk::IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL;
	VkImageMemoryBarrier barrier = {
		.s_type = vk::STRUCTURE_TYPE_IMAGE_MEMORY_BARRIER,
		.src_access_mask = to_transfer ? 0 : vk::ACCESS_TRANSFER_WRITE,
		.dst_access_mask = to_transfer ? vk::ACCESS_TRANSFER_WRITE : vk::ACCESS_SHADER_READ,
		.old_layout = old_layout,
		.new_layout = new_layout,
		.src_queue_family_index = vk::QUEUE_FAMILY_IGNORED,
		.dst_queue_family_index = vk::QUEUE_FAMILY_IGNORED,
		.image = image,
		.subresource_range = { vk::IMAGE_ASPECT_COLOR, 0, 1, 0, 1 }
	};
	VkFlags src = to_transfer ? vk::PIPELINE_STAGE_TOP_OF_PIPE : vk::PIPELINE_STAGE_TRANSFER;
	VkFlags dst = to_transfer ? vk::PIPELINE_STAGE_TRANSFER : vk::PIPELINE_STAGE_FRAGMENT_SHADER;
	vk::cmd_pipeline_barrier(cmd, src, dst, 0, 0, null, 0, null, 1, &barrier);
}

<* Log `what` with `result` and fail when the result is an error. *>
fn void? check(VkResult result, String what) {
	if (result >= 0) return;
	logging::error("%s failed: VkResult %d", what, result);
	return VULKAN_FAILED~;
}
