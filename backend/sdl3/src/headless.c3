// Rendering into an offscreen texture and reading the pixels back, for image tests.
module cubeui_sdl3;
import cubeui, text, cubeui_sdl3::sdl;

<* An offscreen RGBA texture and a buffer to read it back through, with the renderer that draws into it. *>
struct Headless {
	void* device;
	void* texture;
	void* download;
	Renderer renderer;
	uint width, height; // physical pixels
	float scale;
}

<* A `width` x `height` logical-pixel target at `scale` physical pixels per logical pixel. *>
fn Headless*? open_headless(Headless* self, uint width, uint height, float scale = 1) {
	// SDL creates GPU devices only with video initialized
	if (!sdl::init(sdl::INIT_VIDEO)) return failed("SDL_Init")~;
	self.scale = scale;
	self.width = (uint)(width * scale);
	self.height = (uint)(height * scale);

	self.device = sdl::create_gpu_device(sdl::SHADERFORMAT_MSL, false, null);
	if (!self.device) return failed("SDL_CreateGPUDevice")~;
	self.texture = sdl::create_gpu_texture(
		self.device,
		&&(TextureCreateInfo) {
			.format = sdl::TEXTUREFORMAT_R8G8B8A8_UNORM,
			.usage = sdl::TEXTUREUSAGE_COLOR_TARGET,
			.width = self.width,
			.height = self.height,
			.layer_count_or_depth = 1,
			.num_levels = 1,
		}
	);
	if (!self.texture) return failed("SDL_CreateGPUTexture")~;
	self.download = sdl::create_gpu_transfer_buffer(
		self.device,
		&&(TransferBufferCreateInfo) {
			.usage = sdl::TRANSFERBUFFERUSAGE_DOWNLOAD,
			.size = self.width * self.height * 4,
		}
	);
	if (!self.download) return failed("SDL_CreateGPUTransferBuffer")~;
	self.renderer.init(self.device, sdl::TEXTUREFORMAT_R8G8B8A8_UNORM)!;
	return self;
}

<* Release the renderer, the texture, the buffer, the device and SDL; does nothing when no device was created. *>
fn void Headless.close(&self) {
	if (!self.device) return;
	self.renderer.free();
	if (self.download) sdl::release_gpu_transfer_buffer(self.device, self.download);
	if (self.texture) sdl::release_gpu_texture(self.device, self.texture);
	sdl::destroy_gpu_device(self.device);
	sdl::quit();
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
	ShaderSource[] shaders = { }
) {
	void* cmd = sdl::acquire_gpu_command_buffer(self.device);
	if (!cmd) return failed("SDL_AcquireGPUCommandBuffer")~;

	float[<2>] size = { self.width / self.scale, self.height / self.scale };
	self.renderer.draw(cmd, self.texture, clear, quads, size, self.scale, glyphs, images, shaders);
	void* copy = sdl::begin_gpu_copy_pass(cmd);
	sdl::download_from_gpu_texture(
		copy,
		&&(TextureRegion) { .texture = self.texture, .w = self.width, .h = self.height, .d = 1 },
		&&(TextureTransferInfo) { .transfer_buffer = self.download }
	);
	sdl::end_gpu_copy_pass(copy);
	if (!sdl::submit_gpu_command_buffer(cmd)) return failed("SDL_SubmitGPUCommandBuffer")~;
	sdl::wait_for_gpu_idle(self.device);

	char* mapped = sdl::map_gpu_transfer_buffer(self.device, self.download, false);
	if (!mapped) return failed("SDL_MapGPUTransferBuffer")~;
	char[] pixels = alloc::clone_slice(allocator, mapped[:self.width * self.height * 4]);
	sdl::unmap_gpu_transfer_buffer(self.device, self.download);
	return pixels;
}
