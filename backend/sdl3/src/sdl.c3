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
const uint EVENT_SYSTEM_THEME_CHANGED = 0x108;
const int SYSTEM_THEME_DARK = 2;
const uint EVENT_WINDOW_EXPOSED = 0x204;
const uint EVENT_WINDOW_PIXEL_SIZE_CHANGED = 0x207;
const uint EVENT_WINDOW_CLOSE_REQUESTED = 0x210;
const uint EVENT_KEY_DOWN = 0x300;
const uint EVENT_KEY_UP = 0x301;
const uint EVENT_TEXT_EDITING = 0x302;
const uint EVENT_TEXT_INPUT = 0x303;

const ushort KMOD_SHIFT = 0x0003;
const ushort KMOD_CTRL = 0x00c0;
const ushort KMOD_ALT = 0x0300;
const ushort KMOD_GUI = 0x0c00;
const uint EVENT_MOUSE_MOTION = 0x400;
const uint EVENT_MOUSE_BUTTON_DOWN = 0x401;
const uint EVENT_MOUSE_BUTTON_UP = 0x402;
const uint EVENT_MOUSE_WHEEL = 0x403;
const uint EVENT_DROP_FILE = 0x1000;
const uint EVENT_DROP_COMPLETE = 0x1003;
const uint EVENT_USER = 0x8000;

const CInt SYSTEM_CURSOR_DEFAULT = 0;
const CInt SYSTEM_CURSOR_TEXT = 1;
const CInt SYSTEM_CURSOR_WAIT = 2;
const CInt SYSTEM_CURSOR_CROSSHAIR = 3;
const CInt SYSTEM_CURSOR_PROGRESS = 4;
const CInt SYSTEM_CURSOR_NWSE_RESIZE = 5;
const CInt SYSTEM_CURSOR_NESW_RESIZE = 6;
const CInt SYSTEM_CURSOR_EW_RESIZE = 7;
const CInt SYSTEM_CURSOR_NS_RESIZE = 8;
const CInt SYSTEM_CURSOR_MOVE = 9;
const CInt SYSTEM_CURSOR_NOT_ALLOWED = 10;
const CInt SYSTEM_CURSOR_POINTER = 11;

const CInt HITTEST_NORMAL = 0;
const CInt HITTEST_DRAGGABLE = 1;
const CInt HITTEST_RESIZE_TOPLEFT = 2;
const CInt HITTEST_RESIZE_TOP = 3;
const CInt HITTEST_RESIZE_TOPRIGHT = 4;
const CInt HITTEST_RESIZE_RIGHT = 5;
const CInt HITTEST_RESIZE_BOTTOMRIGHT = 6;
const CInt HITTEST_RESIZE_BOTTOM = 7;
const CInt HITTEST_RESIZE_BOTTOMLEFT = 8;
const CInt HITTEST_RESIZE_LEFT = 9;

struct KeyboardEvent {
	uint type, reserved;
	ulong timestamp;
	uint window_id, which;
	CInt scancode;
	uint key;
	ushort mod, raw;
	bool down, repeat;
}

struct MouseMotionEvent {
	uint type, reserved;
	ulong timestamp;
	uint window_id, which, state;
	float x, y, xrel, yrel;
}

struct MouseButtonEvent {
	uint type, reserved;
	ulong timestamp;
	uint window_id, which;
	char button;
	bool down;
	char clicks, padding;
	float x, y;
}

struct MouseWheelEvent {
	uint type, reserved;
	ulong timestamp;
	uint window_id, which;
	float x, y;
	CInt direction;
	float mouse_x, mouse_y;
	int integer_x, integer_y;
}

struct TextEditingEvent {
	uint type, reserved;
	ulong timestamp;
	uint window_id;
	ZString text;
	int start, length;
}

struct TextInputEvent {
	uint type, reserved;
	ulong timestamp;
	uint window_id;
	ZString text;
}

struct Rect {
	CInt x, y, w, h;
}

extern fn bool start_text_input(void* window) @cname("SDL_StartTextInput");
extern fn bool stop_text_input(void* window) @cname("SDL_StopTextInput");
extern fn bool set_text_input_area(void* window, Rect* rect, CInt cursor) @cname("SDL_SetTextInputArea");
extern fn bool set_clipboard_text(ZString text) @cname("SDL_SetClipboardText");
extern fn ZString get_clipboard_text() @cname("SDL_GetClipboardText");
extern fn void free(void* mem) @cname("SDL_free");

struct DropEvent {
	uint type, reserved;
	ulong timestamp;
	uint window_id;
	float x, y;
	ZString source;
	ZString data;
}

struct WindowEvent {
	uint type, reserved;
	ulong timestamp;
	uint window_id;
	CInt data1, data2;
}

union SdlEvent {
	uint type;
	WindowEvent window;
	KeyboardEvent key;
	MouseMotionEvent motion;
	MouseButtonEvent button;
	MouseWheelEvent wheel;
	TextEditingEvent edit;
	TextInputEvent text;
	DropEvent drop;
	char[128] padding;
}

struct ColorTargetInfo {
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
extern fn bool set_hint(ZString name, ZString value) @cname("SDL_SetHint");
extern fn void quit() @cname("SDL_Quit");
extern fn void* create_system_cursor(CInt id) @cname("SDL_CreateSystemCursor");
extern fn bool set_cursor(void* cursor) @cname("SDL_SetCursor");
extern fn void destroy_cursor(void* cursor) @cname("SDL_DestroyCursor");
extern fn uint get_key_from_scancode(CInt scancode, ushort mod, bool key_event) @cname("SDL_GetKeyFromScancode");
extern fn ZString get_error() @cname("SDL_GetError");
extern fn void* create_window(ZString title, CInt w, CInt h, ulong flags) @cname("SDL_CreateWindow");
extern fn void destroy_window(void* window) @cname("SDL_DestroyWindow");
extern fn uint get_window_id(void* window) @cname("SDL_GetWindowID");
extern fn bool get_window_size(void* window, CInt* w, CInt* h) @cname("SDL_GetWindowSize");
extern fn bool poll_event(SdlEvent* event) @cname("SDL_PollEvent");
extern fn bool push_event(SdlEvent* event) @cname("SDL_PushEvent");
extern fn ushort get_mod_state() @cname("SDL_GetModState");
extern fn int get_system_theme() @cname("SDL_GetSystemTheme");
extern fn bool wait_event_timeout(SdlEvent* event, int timeout_ms) @cname("SDL_WaitEventTimeout");
extern fn void* create_gpu_device(uint formats, bool debug_mode, ZString name) @cname("SDL_CreateGPUDevice");
extern fn ZString get_gpu_device_driver(void* device) @cname("SDL_GetGPUDeviceDriver");
extern fn void destroy_gpu_device(void* device) @cname("SDL_DestroyGPUDevice");
extern fn bool claim_window_for_gpu_device(void* device, void* window) @cname("SDL_ClaimWindowForGPUDevice");
extern fn void release_window_from_gpu_device(void* device, void* window) @cname("SDL_ReleaseWindowFromGPUDevice");
extern fn void* acquire_gpu_command_buffer(void* device) @cname("SDL_AcquireGPUCommandBuffer");
extern fn bool wait_and_acquire_gpu_swapchain_texture(
	void* cmd,
	void* window,
	void** texture,
	uint* w,
	uint* h
) @cname("SDL_WaitAndAcquireGPUSwapchainTexture");
extern fn void* begin_gpu_render_pass(
	void* cmd,
	ColorTargetInfo* targets,
	uint count,
	void* depth
) @cname("SDL_BeginGPURenderPass");
extern fn void end_gpu_render_pass(void* pass) @cname("SDL_EndGPURenderPass");
extern fn bool submit_gpu_command_buffer(void* cmd) @cname("SDL_SubmitGPUCommandBuffer");

const uint SHADERSTAGE_VERTEX = 0;
const uint SHADERSTAGE_FRAGMENT = 1;
const CInt PRIMITIVETYPE_TRIANGLESTRIP = 1;
const CInt VERTEXINPUTRATE_INSTANCE = 1;
const CInt VERTEXELEMENTFORMAT_FLOAT4 = 12;
const CInt BLENDFACTOR_ONE = 2;
const CInt BLENDFACTOR_SRC_ALPHA = 7;
const CInt BLENDFACTOR_ONE_MINUS_SRC_ALPHA = 8;
const CInt BLENDOP_ADD = 1;
const uint BUFFERUSAGE_VERTEX = 1;
const CInt TRANSFERBUFFERUSAGE_UPLOAD = 0;

struct ShaderCreateInfo {
	usz code_size;
	char* code;
	ZString entrypoint;
	uint format, stage;
	uint num_samplers, num_storage_textures, num_storage_buffers, num_uniform_buffers;
	uint props;
}

struct VertexBufferDescription {
	uint slot, pitch;
	CInt input_rate;
	uint instance_step_rate;
}
struct VertexAttribute {
	uint location, buffer_slot;
	CInt format;
	uint offset;
}
struct VertexInputState {
	VertexBufferDescription* vertex_buffer_descriptions;
	uint num_vertex_buffers;
	VertexAttribute* vertex_attributes;
	uint num_vertex_attributes;
}
struct StencilOpState {
	CInt fail_op, pass_op, depth_fail_op, compare_op;
}
struct ColorTargetBlendState {
	CInt src_color_blendfactor, dst_color_blendfactor, color_blend_op;
	CInt src_alpha_blendfactor, dst_alpha_blendfactor, alpha_blend_op;
	char color_write_mask;
	bool enable_blend, enable_color_write_mask;
	char padding1, padding2;
}
struct RasterizerState {
	CInt fill_mode, cull_mode, front_face;
	float depth_bias_constant_factor, depth_bias_clamp, depth_bias_slope_factor;
	bool enable_depth_bias, enable_depth_clip;
	char padding1, padding2;
}
struct MultisampleState {
	CInt sample_count;
	uint sample_mask;
	bool enable_mask, enable_alpha_to_coverage;
	char padding2, padding3;
}
struct DepthStencilState {
	CInt compare_op;
	StencilOpState back_stencil_state, front_stencil_state;
	char compare_mask, write_mask;
	bool enable_depth_test, enable_depth_write, enable_stencil_test;
	char padding1, padding2, padding3;
}
struct ColorTargetDescription {
	CInt format;
	ColorTargetBlendState blend_state;
}
struct GraphicsPipelineTargetInfo {
	ColorTargetDescription* color_target_descriptions;
	uint num_color_targets;
	CInt depth_stencil_format;
	bool has_depth_stencil_target;
	char padding1, padding2, padding3;
}
struct GraphicsPipelineCreateInfo {
	void* vertex_shader;
	void* fragment_shader;
	VertexInputState vertex_input_state;
	CInt primitive_type;
	RasterizerState rasterizer_state;
	MultisampleState multisample_state;
	DepthStencilState depth_stencil_state;
	GraphicsPipelineTargetInfo target_info;
	uint props;
}
struct BufferCreateInfo {
	uint usage, size, props;
}
struct TransferBufferCreateInfo {
	CInt usage;
	uint size, props;
}
struct TransferBufferLocation {
	void* transfer_buffer;
	uint offset;
}
struct BufferRegion {
	void* buffer;
	uint offset, size;
}
struct BufferBinding {
	void* buffer;
	uint offset;
}

extern fn float get_window_pixel_density(void* window) @cname("SDL_GetWindowPixelDensity");
extern fn CInt get_gpu_swapchain_texture_format(void* device, void* window) @cname("SDL_GetGPUSwapchainTextureFormat");
extern fn void* create_gpu_shader(void* device, ShaderCreateInfo* info) @cname("SDL_CreateGPUShader");
extern fn void release_gpu_shader(void* device, void* shader) @cname("SDL_ReleaseGPUShader");
extern fn void* create_gpu_graphics_pipeline(
	void* device,
	GraphicsPipelineCreateInfo* info
) @cname("SDL_CreateGPUGraphicsPipeline");
extern fn void release_gpu_graphics_pipeline(void* device, void* pipeline) @cname("SDL_ReleaseGPUGraphicsPipeline");
extern fn void* create_gpu_buffer(void* device, BufferCreateInfo* info) @cname("SDL_CreateGPUBuffer");
extern fn void release_gpu_buffer(void* device, void* buffer) @cname("SDL_ReleaseGPUBuffer");
extern fn void* create_gpu_transfer_buffer(
	void* device,
	TransferBufferCreateInfo* info
) @cname("SDL_CreateGPUTransferBuffer");
extern fn void release_gpu_transfer_buffer(void* device, void* buffer) @cname("SDL_ReleaseGPUTransferBuffer");
extern fn void* map_gpu_transfer_buffer(void* device, void* buffer, bool cycle) @cname("SDL_MapGPUTransferBuffer");
extern fn void unmap_gpu_transfer_buffer(void* device, void* buffer) @cname("SDL_UnmapGPUTransferBuffer");
extern fn void* begin_gpu_copy_pass(void* cmd) @cname("SDL_BeginGPUCopyPass");
extern fn void upload_to_gpu_buffer(
	void* pass,
	TransferBufferLocation* source,
	BufferRegion* destination,
	bool cycle
) @cname("SDL_UploadToGPUBuffer");
extern fn void end_gpu_copy_pass(void* pass) @cname("SDL_EndGPUCopyPass");
extern fn void bind_gpu_graphics_pipeline(void* pass, void* pipeline) @cname("SDL_BindGPUGraphicsPipeline");
extern fn void bind_gpu_vertex_buffers(
	void* pass,
	uint first_slot,
	BufferBinding* bindings,
	uint count
) @cname("SDL_BindGPUVertexBuffers");
extern fn void push_gpu_vertex_uniform_data(
	void* cmd,
	uint slot,
	void* data,
	uint length
) @cname("SDL_PushGPUVertexUniformData");
extern fn void push_gpu_fragment_uniform_data(
	void* cmd,
	uint slot,
	void* data,
	uint length
) @cname("SDL_PushGPUFragmentUniformData");
extern fn void draw_gpu_primitives(
	void* pass,
	uint vertices,
	uint instances,
	uint first_vertex,
	uint first_instance
) @cname("SDL_DrawGPUPrimitives");

const CInt TEXTUREFORMAT_R8G8B8A8_UNORM = 4;
const uint TEXTUREUSAGE_COLOR_TARGET = 1 << 1;
const CInt TRANSFERBUFFERUSAGE_DOWNLOAD = 1;

struct TextureCreateInfo {
	CInt type, format;
	uint usage, width, height, layer_count_or_depth, num_levels;
	CInt sample_count;
	uint props;
}
struct TextureRegion {
	void* texture;
	uint mip_level, layer, x, y, z, w, h, d;
}
struct TextureTransferInfo {
	void* transfer_buffer;
	uint offset, pixels_per_row, rows_per_layer;
}

extern fn void* create_gpu_texture(void* device, TextureCreateInfo* info) @cname("SDL_CreateGPUTexture");
extern fn void release_gpu_texture(void* device, void* texture) @cname("SDL_ReleaseGPUTexture");
extern fn void download_from_gpu_texture(
	void* pass,
	TextureRegion* source,
	TextureTransferInfo* destination
) @cname("SDL_DownloadFromGPUTexture");
extern fn bool wait_for_gpu_idle(void* device) @cname("SDL_WaitForGPUIdle");

alias EventFilter = fn bool(void* data, SdlEvent* event);
extern fn bool add_event_watch(EventFilter filter, void* data) @cname("SDL_AddEventWatch");
extern fn void remove_event_watch(EventFilter filter, void* data) @cname("SDL_RemoveEventWatch");
extern fn void upload_to_gpu_texture(
	void* pass,
	TextureTransferInfo* source,
	TextureRegion* destination,
	bool cycle
) @cname("SDL_UploadToGPUTexture");

const CInt TEXTURETYPE_2D = 0;
const CInt TEXTUREFORMAT_R8_UNORM = 2;
const uint TEXTUREUSAGE_SAMPLER = 1 << 0;
const CInt FILTER_LINEAR = 1;
const CInt SAMPLERMIPMAPMODE_NEAREST = 0;
const CInt SAMPLERADDRESSMODE_CLAMP_TO_EDGE = 2;

struct SamplerCreateInfo {
	CInt min_filter, mag_filter, mipmap_mode;
	CInt address_mode_u, address_mode_v, address_mode_w;
	float mip_lod_bias, max_anisotropy;
	CInt compare_op;
	float min_lod, max_lod;
	bool enable_anisotropy, enable_compare;
	char padding1, padding2;
	uint props;
}
struct TextureSamplerBinding {
	void* texture;
	void* sampler;
}

extern fn void* create_gpu_sampler(void* device, SamplerCreateInfo* info) @cname("SDL_CreateGPUSampler");
extern fn void release_gpu_sampler(void* device, void* sampler) @cname("SDL_ReleaseGPUSampler");
extern fn void bind_gpu_fragment_samplers(
	void* pass,
	uint first_slot,
	TextureSamplerBinding* bindings,
	uint count
) @cname("SDL_BindGPUFragmentSamplers");

const ulong WINDOW_BORDERLESS = 0x10;
const ulong WINDOW_ALWAYS_ON_TOP = 0x10000;
const ulong WINDOW_TRANSPARENT = 0x40000000;
const ZString PROP_WINDOW_COCOA_WINDOW_POINTER = "SDL.window.cocoa.window";

struct Point {
	CInt x, y;
}
alias HitTestFn = fn CInt(void* window, Point* area, void* data);

extern fn bool set_window_hit_test(void* window, HitTestFn callback, void* data) @cname("SDL_SetWindowHitTest");
extern fn bool set_window_minimum_size(void* window, CInt w, CInt h) @cname("SDL_SetWindowMinimumSize");
extern fn uint get_window_properties(void* window) @cname("SDL_GetWindowProperties");
extern fn void* get_pointer_property(uint props, ZString name, void* default_value) @cname("SDL_GetPointerProperty");
