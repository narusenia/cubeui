// The part of the SDL3 C API this backend uses.
module cubeui_sdl3::sdl;

const uint INIT_VIDEO = 0x20;
const ulong WINDOW_RESIZABLE = 0x20;
const ulong WINDOW_HIGH_PIXEL_DENSITY = 0x2000;
const uint SHADERFORMAT_SPIRV = 1 << 1;
const uint SHADERFORMAT_DXIL = 1 << 3;
const uint SHADERFORMAT_MSL = 1 << 4;
const CInt LOADOP_CLEAR = 1;
const CInt STOREOP_STORE = 0;

const uint EVENT_QUIT = 0x100;
const uint EVENT_WINDOW_EXPOSED = 0x204;
const uint EVENT_WINDOW_PIXEL_SIZE_CHANGED = 0x207;
const uint EVENT_WINDOW_CLOSE_REQUESTED = 0x210;
const uint EVENT_KEY_DOWN = 0x300;
const uint EVENT_KEY_UP = 0x301;
const uint EVENT_MOUSE_MOTION = 0x400;
const uint EVENT_MOUSE_BUTTON_DOWN = 0x401;
const uint EVENT_MOUSE_BUTTON_UP = 0x402;
const uint EVENT_MOUSE_WHEEL = 0x403;

struct KeyboardEvent
{
	uint type, reserved;
	ulong timestamp;
	uint window_id, which;
	CInt scancode;
	uint key;
	ushort mod, raw;
	bool down, repeat;
}

struct MouseMotionEvent
{
	uint type, reserved;
	ulong timestamp;
	uint window_id, which, state;
	float x, y, xrel, yrel;
}

struct MouseButtonEvent
{
	uint type, reserved;
	ulong timestamp;
	uint window_id, which;
	char button;
	bool down;
	char clicks, padding;
	float x, y;
}

struct MouseWheelEvent
{
	uint type, reserved;
	ulong timestamp;
	uint window_id, which;
	float x, y;
	CInt direction;
	float mouse_x, mouse_y;
	int integer_x, integer_y;
}

union SdlEvent
{
	uint type;
	KeyboardEvent key;
	MouseMotionEvent motion;
	MouseButtonEvent button;
	MouseWheelEvent wheel;
	char[128] padding;
}

struct ColorTargetInfo
{
	void* texture;
	uint mip_level, layer_or_depth_plane;
	float[4] clear_color;
	CInt load_op, store_op;
	void* resolve_texture;
	uint resolve_mip_level, resolve_layer;
	bool cycle, cycle_resolve_texture;
	char padding1, padding2;
}

extern fn bool init(uint flags) @cname("SDL_Init");
extern fn void quit() @cname("SDL_Quit");
extern fn ZString get_error() @cname("SDL_GetError");
extern fn void* create_window(ZString title, CInt w, CInt h, ulong flags) @cname("SDL_CreateWindow");
extern fn void destroy_window(void* window) @cname("SDL_DestroyWindow");
extern fn bool get_window_size(void* window, CInt* w, CInt* h) @cname("SDL_GetWindowSize");
extern fn bool poll_event(SdlEvent* event) @cname("SDL_PollEvent");
extern fn bool wait_event(SdlEvent* event) @cname("SDL_WaitEvent");
extern fn void* create_gpu_device(uint formats, bool debug_mode, ZString name) @cname("SDL_CreateGPUDevice");
extern fn void destroy_gpu_device(void* device) @cname("SDL_DestroyGPUDevice");
extern fn bool claim_window_for_gpu_device(void* device, void* window) @cname("SDL_ClaimWindowForGPUDevice");
extern fn void release_window_from_gpu_device(void* device, void* window) @cname("SDL_ReleaseWindowFromGPUDevice");
extern fn void* acquire_gpu_command_buffer(void* device) @cname("SDL_AcquireGPUCommandBuffer");
extern fn bool wait_and_acquire_gpu_swapchain_texture(void* cmd, void* window, void** texture, uint* w, uint* h) @cname("SDL_WaitAndAcquireGPUSwapchainTexture");
extern fn void* begin_gpu_render_pass(void* cmd, ColorTargetInfo* targets, uint count, void* depth) @cname("SDL_BeginGPURenderPass");
extern fn void end_gpu_render_pass(void* pass) @cname("SDL_EndGPURenderPass");
extern fn bool submit_gpu_command_buffer(void* cmd) @cname("SDL_SubmitGPUCommandBuffer");
