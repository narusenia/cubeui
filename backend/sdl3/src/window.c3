// cubeui's Backend on SDL3: a window, its events, and drawing through SDL_GPU.
module cubeui_sdl3;
import cubeui, cubeui_sdl3::sdl, std::io;

excuse SDL_FAILED;

struct Window (Backend)
{
	void* window;
	void* device;
}

fn Window*? open(Window* self, String title, int width, int height)
{
	if (!sdl::init(sdl::INIT_VIDEO)) return failed("SDL_Init");
	self.window = sdl::create_window(title.zstr_tcopy(), width, height, sdl::WINDOW_RESIZABLE | sdl::WINDOW_HIGH_PIXEL_DENSITY);
	if (!self.window) return failed("SDL_CreateWindow");
	self.device = sdl::create_gpu_device(sdl::SHADERFORMAT_MSL | sdl::SHADERFORMAT_SPIRV | sdl::SHADERFORMAT_DXIL, false, null);
	if (!self.device) return failed("SDL_CreateGPUDevice");
	if (!sdl::claim_window_for_gpu_device(self.device, self.window)) return failed("SDL_ClaimWindowForGPUDevice");
	return self;
}

fn void Window.close(&self)
{
	if (self.device)
	{
		sdl::release_window_from_gpu_device(self.device, self.window);
		sdl::destroy_gpu_device(self.device);
	}
	if (self.window) sdl::destroy_window(self.window);
	sdl::quit();
}

fn bool Window.next_event(&self, Event* event, bool wait) @dynamic
{
	SdlEvent e;
	if (!(wait ? sdl::wait_event(&e) : sdl::poll_event(&e))) return false;
	*event = translate(&e);
	return true;
}

fn float[<2>] Window.size(&self) @dynamic
{
	CInt w, h;
	sdl::get_window_size(self.window, &w, &h);
	return { w, h };
}

fn void Window.draw(&self, Color clear) @dynamic
{
	void* cmd = sdl::acquire_gpu_command_buffer(self.device);
	if (!cmd) return;
	void* target;
	if (sdl::wait_and_acquire_gpu_swapchain_texture(cmd, self.window, &target, null, null) && target)
	{
		ColorTargetInfo info = {
			.texture = target,
			.clear_color = { clear.r / 255f, clear.g / 255f, clear.b / 255f, clear.a / 255f },
			.load_op = sdl::LOADOP_CLEAR,
			.store_op = sdl::STOREOP_STORE,
		};
		sdl::end_gpu_render_pass(sdl::begin_gpu_render_pass(cmd, &info, 1, null));
	}
	sdl::submit_gpu_command_buffer(cmd);
}

fn Event translate(SdlEvent* e) @private
{
	switch (e.type)
	{
		case sdl::EVENT_QUIT:
		case sdl::EVENT_WINDOW_CLOSE_REQUESTED: return { .kind = QUIT };
		case sdl::EVENT_WINDOW_PIXEL_SIZE_CHANGED: return { .kind = RESIZE };
		case sdl::EVENT_WINDOW_EXPOSED: return { .kind = REDRAW };
		case sdl::EVENT_MOUSE_MOTION: return { .kind = POINTER_MOVE, .x = e.motion.x, .y = e.motion.y };
		case sdl::EVENT_MOUSE_BUTTON_DOWN: return { .kind = POINTER_DOWN, .x = e.button.x, .y = e.button.y, .button = e.button.button };
		case sdl::EVENT_MOUSE_BUTTON_UP: return { .kind = POINTER_UP, .x = e.button.x, .y = e.button.y, .button = e.button.button };
		case sdl::EVENT_MOUSE_WHEEL: return { .kind = SCROLL, .x = e.wheel.x, .y = e.wheel.y };
		case sdl::EVENT_KEY_DOWN: return { .kind = KEY_DOWN, .key = e.key.key };
		case sdl::EVENT_KEY_UP: return { .kind = KEY_UP, .key = e.key.key };
		default: return { .kind = NONE };
	}
}

fn void*? failed(String what) @private
{
	io::eprintfn("%s failed: %s", what, sdl::get_error());
	return SDL_FAILED~;
}
