// Draws quads into a GPU texture; shared by the window and headless rendering.
module cubeui_sdl3;
import cubeui, text, cubeui_sdl3::sdl, cubeui_sdl3::shaders, cubeui_sdl3::logging;

// c3fmt off: c3fmt 0.3.4 does not know `excuse` and indents it
<* An SDL call failed; its name and SDL's reason were logged. *>
excuse SDL_FAILED;
// c3fmt on

<* Draws quads on a GPU device; owns its pipeline, buffers, sampler and atlas texture, which `free` releases. *>
struct Renderer {
	void* device;
	void* pipeline;
	void* quads; // instance buffer on the GPU
	void* upload; // transfer buffer of the same size
	uint quad_capacity;
	void* sampler;
	void* glyphs; // the atlas texture; 2 x 2 until an atlas is drawn with
	void* glyph_upload;
	uint glyphs_width, glyphs_height;
}

<* Uniforms of the quad shader; matches `Viewport` in quad.slang. *>
struct Viewport {
	float[2] size;
	float scale;
	float unused;
}

<*
 Create on `device` the pipeline for target textures of `format`, the sampler and a 2 x 2 atlas texture.
 Returns `self`; when SDL refuses, logs SDL's reason and fails with SDL_FAILED. Call `free` either way.
*>
fn Renderer*? Renderer.init(&self, void* device, CInt format) {
	self.device = device;
	self.pipeline = quad_pipeline(device, format)!;
	self.sampler = sdl::create_gpu_sampler(
		device,
		&&(SamplerCreateInfo) {
			.min_filter = sdl::FILTER_LINEAR,
			.mag_filter = sdl::FILTER_LINEAR,
			.mipmap_mode = sdl::SAMPLERMIPMAPMODE_NEAREST,
			.address_mode_u = sdl::SAMPLERADDRESSMODE_CLAMP_TO_EDGE,
			.address_mode_v = sdl::SAMPLERADDRESSMODE_CLAMP_TO_EDGE,
			.address_mode_w = sdl::SAMPLERADDRESSMODE_CLAMP_TO_EDGE,
		}
	);
	if (!self.sampler) return failed("SDL_CreateGPUSampler")~;
	self.resize_glyphs(2, 2)!; // SDL needs a bound texture, and transfer buffers of 4 bytes or more
	return self;
}

<* Release what the renderer created on its device; the device itself stays. *>
fn void Renderer.free(&self) {
	if (self.quads) sdl::release_gpu_buffer(self.device, self.quads);
	if (self.upload) sdl::release_gpu_transfer_buffer(self.device, self.upload);
	if (self.pipeline) sdl::release_gpu_graphics_pipeline(self.device, self.pipeline);
	if (self.sampler) sdl::release_gpu_sampler(self.device, self.sampler);
	if (self.glyphs) sdl::release_gpu_texture(self.device, self.glyphs);
	if (self.glyph_upload) sdl::release_gpu_transfer_buffer(self.device, self.glyph_upload);
}

<* Replace the atlas texture and its upload buffer with ones of `width` x `height` pixels. *>
fn void? Renderer.resize_glyphs(&self, uint width, uint height) {
	if (self.glyphs) sdl::release_gpu_texture(self.device, self.glyphs);
	if (self.glyph_upload) sdl::release_gpu_transfer_buffer(self.device, self.glyph_upload);
	self.glyphs_width = self.glyphs_height = 0;

	self.glyphs = sdl::create_gpu_texture(
		self.device,
		&&(TextureCreateInfo) {
			.type = sdl::TEXTURETYPE_2D,
			.format = sdl::TEXTUREFORMAT_R8_UNORM,
			.usage = sdl::TEXTUREUSAGE_SAMPLER,
			.width = width,
			.height = height,
			.layer_count_or_depth = 1,
			.num_levels = 1,
		}
	);
	if (!self.glyphs) return failed("SDL_CreateGPUTexture")~;
	self.glyph_upload = sdl::create_gpu_transfer_buffer(
		self.device,
		&&(TransferBufferCreateInfo) { .usage = sdl::TRANSFERBUFFERUSAGE_UPLOAD, .size = width * height }
	);
	if (!self.glyph_upload) return failed("SDL_CreateGPUTransferBuffer")~;
	self.glyphs_width = width;
	self.glyphs_height = height;
}

<*
 Copy the atlas to the GPU on `cmd` when its size changed or it is dirty, and clear `dirty`.
 False when the GPU refused.
*>
fn bool Renderer.upload_glyphs(&self, void* cmd, text::Atlas* atlas) {
	if (atlas.width != self.glyphs_width || atlas.height != self.glyphs_height) {
		if (catch self.resize_glyphs(atlas.width, atlas.height)) return false;
	} else if (!atlas.dirty) {
		return true;
	}

	void* mapped = sdl::map_gpu_transfer_buffer(self.device, self.glyph_upload, true);
	if (!mapped) return false;
	mem::copy(mapped, atlas.pixels.ptr, atlas.pixels.len);
	sdl::unmap_gpu_transfer_buffer(self.device, self.glyph_upload);

	void* copy = sdl::begin_gpu_copy_pass(cmd);
	sdl::upload_to_gpu_texture(
		copy,
		&&(TextureTransferInfo) { .transfer_buffer = self.glyph_upload },
		&&(TextureRegion) { .texture = self.glyphs, .w = atlas.width, .h = atlas.height, .d = 1 },
		true
	);
	sdl::end_gpu_copy_pass(copy);
	atlas.dirty = false;
	return true;
}

<*
 Record a pass that clears `target` and draws `quads`; `size` is the logical size, `scale` the pixel density.
 Glyph quads sample `glyphs`, uploaded first when it changed.
*>
fn void Renderer.draw(
	&self,
	void* cmd,
	void* target,
	Color clear,
	Quad[] quads,
	float[<2>] size,
	float scale,
	text::Atlas* glyphs = null
) {
	if (glyphs && !self.upload_glyphs(cmd, glyphs)) {
		logging::warn("uploading the glyph atlas failed: %s; the frame is drawn empty", sdl::get_error());
		quads = { };
	}
	if (quads.len && !self.upload_quads(cmd, quads)) {
		logging::warn("uploading %d quads failed: %s; the frame is drawn empty", quads.len, sdl::get_error());
		quads = { };
	}

	ColorTargetInfo info = {
		.texture = target,
		.clear_color = cubeui::to_float(clear),
		.load_op = sdl::LOADOP_CLEAR,
		.store_op = sdl::STOREOP_STORE,
	};
	void* pass = sdl::begin_gpu_render_pass(cmd, &info, 1, null);
	if (quads.len) {
		Viewport viewport = { { size.x, size.y }, scale, 0 };
		sdl::bind_gpu_graphics_pipeline(pass, self.pipeline);
		sdl::bind_gpu_vertex_buffers(pass, 0, &&(BufferBinding) { self.quads, 0 }, 1);
		sdl::bind_gpu_fragment_samplers(pass, 0, &&(TextureSamplerBinding) { self.glyphs, self.sampler }, 1);
		sdl::push_gpu_vertex_uniform_data(cmd, 0, &viewport, Viewport::size);
		sdl::push_gpu_fragment_uniform_data(cmd, 0, &viewport, Viewport::size);
		sdl::draw_gpu_primitives(pass, 4, (uint)quads.len, 0, 0);
	}
	sdl::end_gpu_render_pass(pass);
}

<* Copy `quads` into the instance buffer on `cmd`, growing it when needed. False when the GPU refused a buffer. *>
fn bool Renderer.upload_quads(&self, void* cmd, Quad[] quads) {
	if (quads.len > self.quad_capacity) {
		if (self.quads) sdl::release_gpu_buffer(self.device, self.quads);
		if (self.upload) sdl::release_gpu_transfer_buffer(self.device, self.upload);
		self.quad_capacity = (uint)quads.len * 2;
		uint bytes = self.quad_capacity * Quad::size;
		self.quads = sdl::create_gpu_buffer(
			self.device,
			&&(BufferCreateInfo) { .usage = sdl::BUFFERUSAGE_VERTEX, .size = bytes }
		);
		self.upload = sdl::create_gpu_transfer_buffer(
			self.device,
			&&(TransferBufferCreateInfo) { .usage = sdl::TRANSFERBUFFERUSAGE_UPLOAD, .size = bytes }
		);
		if (!self.quads || !self.upload) {
			self.quad_capacity = 0;
			return false;
		}
		logging::debug("quad buffer grown to %d quads", self.quad_capacity);
	}

	uint bytes = (uint)quads.len * Quad::size;
	void* mapped = sdl::map_gpu_transfer_buffer(self.device, self.upload, true);
	if (!mapped) return false;
	mem::copy(mapped, quads.ptr, bytes);
	sdl::unmap_gpu_transfer_buffer(self.device, self.upload);

	void* copy = sdl::begin_gpu_copy_pass(cmd);
	sdl::upload_to_gpu_buffer(
		copy,
		&&(TransferBufferLocation) { self.upload, 0 },
		&&(BufferRegion) { self.quads, 0, bytes },
		true
	);
	sdl::end_gpu_copy_pass(copy);
	return true;
}

fn void*? quad_pipeline(void* device, CInt format) @private {
	void* vert = shader(device, shaders::QUAD_VERT, sdl::SHADERSTAGE_VERTEX, "vertex_main", 0)!;
	defer sdl::release_gpu_shader(device, vert);
	void* frag = shader(device, shaders::QUAD_FRAG, sdl::SHADERSTAGE_FRAGMENT, "fragment_main", 1)!;
	defer sdl::release_gpu_shader(device, frag);

	VertexBufferDescription buffer = { .slot = 0, .pitch = Quad::size, .input_rate = sdl::VERTEXINPUTRATE_INSTANCE };
	const uint ATTRIBUTES = Quad::size / 16; // one float4 per Quad field
	VertexAttribute[ATTRIBUTES] attributes;
	for (uint i = 0; i < ATTRIBUTES; i++) attributes[i] = {
		.location = i,
		.format = sdl::VERTEXELEMENTFORMAT_FLOAT4,
		.offset = i * 16
	};
	ColorTargetDescription target = {
		.format = format,
		.blend_state = {
			.enable_blend = true,
			.src_color_blendfactor = sdl::BLENDFACTOR_SRC_ALPHA,
			.dst_color_blendfactor = sdl::BLENDFACTOR_ONE_MINUS_SRC_ALPHA,
			.color_blend_op = sdl::BLENDOP_ADD,
			.src_alpha_blendfactor = sdl::BLENDFACTOR_ONE,
			.dst_alpha_blendfactor = sdl::BLENDFACTOR_ONE_MINUS_SRC_ALPHA,
			.alpha_blend_op = sdl::BLENDOP_ADD,
		},
	};

	GraphicsPipelineCreateInfo info = {
		.vertex_shader = vert,
		.fragment_shader = frag,
		.vertex_input_state = { &buffer, 1, &attributes, ATTRIBUTES },
		.primitive_type = sdl::PRIMITIVETYPE_TRIANGLESTRIP,
		.target_info = { .color_target_descriptions = &target, .num_color_targets = 1 },
	};
	void* pipeline = sdl::create_gpu_graphics_pipeline(device, &info);
	if (!pipeline) return failed("SDL_CreateGPUGraphicsPipeline")~;
	return pipeline;
}

fn void*? shader(void* device, char[] code, uint stage, ZString entry, uint samplers) @private {
	ShaderCreateInfo info = {
		.code_size = code.len,
		.code = code.ptr,
		.entrypoint = entry,
		.format = sdl::SHADERFORMAT_MSL,
		.stage = stage,
		.num_samplers = samplers,
		.num_uniform_buffers = 1,
	};
	void* compiled = sdl::create_gpu_shader(device, &info);
	if (!compiled) return failed("SDL_CreateGPUShader")~;
	return compiled;
}

// Log SDL's reason and return the fault to raise.
fn fault failed(String what) @private {
	logging::error("%s failed: %s", what, sdl::get_error());
	return SDL_FAILED;
}
