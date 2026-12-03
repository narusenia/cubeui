// Draws quads into a GPU texture; shared by the window and headless rendering.
module cubeui_sdl3;
import cubeui, cubeui_sdl3::sdl, cubeui_sdl3::shaders, std::io;

excuse SDL_FAILED;

struct Renderer
{
	void* device;
	void* pipeline;
	void* quads;           // instance buffer on the GPU
	void* upload;          // transfer buffer of the same size
	uint quad_capacity;
}

// Uniforms of the quad shader; matches `Viewport` in quad.slang.
struct Viewport
{
	float[2] size;
	float scale;
	float unused;
}

fn Renderer*? Renderer.init(&self, void* device, CInt format)
{
	self.device = device;
	self.pipeline = quad_pipeline(device, format)!;
	return self;
}

fn void Renderer.free(&self)
{
	if (self.quads) sdl::release_gpu_buffer(self.device, self.quads);
	if (self.upload) sdl::release_gpu_transfer_buffer(self.device, self.upload);
	if (self.pipeline) sdl::release_gpu_graphics_pipeline(self.device, self.pipeline);
}

<* Record a pass that clears `target` and draws `quads`; `size` is the logical size, `scale` the pixel density. *>
fn void Renderer.draw(&self, void* cmd, void* target, Color clear, Quad[] quads, float[<2>] size, float scale)
{
	if (quads.len && !self.upload_quads(cmd, quads)) quads = {};
	ColorTargetInfo info = {
		.texture = target,
		.clear_color = cubeui::to_float(clear),
		.load_op = sdl::LOADOP_CLEAR,
		.store_op = sdl::STOREOP_STORE,
	};
	void* pass = sdl::begin_gpu_render_pass(cmd, &info, 1, null);
	if (quads.len)
	{
		Viewport viewport = { { size.x, size.y }, scale, 0 };
		sdl::bind_gpu_graphics_pipeline(pass, self.pipeline);
		sdl::bind_gpu_vertex_buffers(pass, 0, &&(BufferBinding){ self.quads, 0 }, 1);
		sdl::push_gpu_vertex_uniform_data(cmd, 0, &viewport, Viewport::size);
		sdl::push_gpu_fragment_uniform_data(cmd, 0, &viewport, Viewport::size);
		sdl::draw_gpu_primitives(pass, 4, (uint)quads.len, 0, 0);
	}
	sdl::end_gpu_render_pass(pass);
}

// Copy the quads into the instance buffer, growing it when needed. False when the GPU refused a buffer.
fn bool Renderer.upload_quads(&self, void* cmd, Quad[] quads) @private
{
	if (quads.len > self.quad_capacity)
	{
		if (self.quads) sdl::release_gpu_buffer(self.device, self.quads);
		if (self.upload) sdl::release_gpu_transfer_buffer(self.device, self.upload);
		self.quad_capacity = (uint)quads.len * 2;
		uint bytes = self.quad_capacity * Quad::size;
		self.quads = sdl::create_gpu_buffer(self.device, &&(BufferCreateInfo){ .usage = sdl::BUFFERUSAGE_VERTEX, .size = bytes });
		self.upload = sdl::create_gpu_transfer_buffer(self.device, &&(TransferBufferCreateInfo){ .usage = sdl::TRANSFERBUFFERUSAGE_UPLOAD, .size = bytes });
		if (!self.quads || !self.upload)
		{
			self.quad_capacity = 0;
			return false;
		}
	}
	uint bytes = (uint)quads.len * Quad::size;
	void* mapped = sdl::map_gpu_transfer_buffer(self.device, self.upload, true);
	if (!mapped) return false;
	mem::copy(mapped, quads.ptr, bytes);
	sdl::unmap_gpu_transfer_buffer(self.device, self.upload);
	void* copy = sdl::begin_gpu_copy_pass(cmd);
	sdl::upload_to_gpu_buffer(copy, &&(TransferBufferLocation){ self.upload, 0 }, &&(BufferRegion){ self.quads, 0, bytes }, true);
	sdl::end_gpu_copy_pass(copy);
	return true;
}

fn void*? quad_pipeline(void* device, CInt format) @private
{
	void* vert = shader(device, shaders::QUAD_VERT, sdl::SHADERSTAGE_VERTEX, "vertex_main")!;
	defer sdl::release_gpu_shader(device, vert);
	void* frag = shader(device, shaders::QUAD_FRAG, sdl::SHADERSTAGE_FRAGMENT, "fragment_main")!;
	defer sdl::release_gpu_shader(device, frag);

	VertexBufferDescription buffer = { .slot = 0, .pitch = Quad::size, .input_rate = sdl::VERTEXINPUTRATE_INSTANCE };
	VertexAttribute[4] attributes;
	for (uint i = 0; i < 4; i++) attributes[i] = { .location = i, .format = sdl::VERTEXELEMENTFORMAT_FLOAT4, .offset = i * 16 };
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
		.vertex_input_state = { &buffer, 1, &attributes, 4 },
		.primitive_type = sdl::PRIMITIVETYPE_TRIANGLESTRIP,
		.target_info = { .color_target_descriptions = &target, .num_color_targets = 1 },
	};
	void* pipeline = sdl::create_gpu_graphics_pipeline(device, &info);
	if (!pipeline) return failed("SDL_CreateGPUGraphicsPipeline")~;
	return pipeline;
}

fn void*? shader(void* device, char[] code, uint stage, ZString entry) @private
{
	ShaderCreateInfo info = {
		.code_size = code.len,
		.code = code.ptr,
		.entrypoint = entry,
		.format = sdl::SHADERFORMAT_MSL,
		.stage = stage,
		.num_uniform_buffers = 1,
	};
	void* s = sdl::create_gpu_shader(device, &info);
	if (!s) return failed("SDL_CreateGPUShader")~;
	return s;
}

// Print SDL's reason and return the fault to raise.
fn fault failed(String what) @private
{
	io::eprintfn("%s failed: %s", what, sdl::get_error());
	return SDL_FAILED;
}
