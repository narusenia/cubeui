// The part of the Vulkan 1.1 API the renderer uses, with the surface and swapchain extensions, mirroring vulkan_core.h
// vulkan_xlib.h and vulkan_win32.h. The functions are loaded at run time from the system's Vulkan loader, so an app starts (and
// reports that Vulkan is missing) where there is none.
module qbui_vulkan::vk;
import std::os, qbui_vulkan::logging;

// c3fmt off: c3fmt 0.3.4 does not know `excuse` and indents it
<* The Vulkan loader or one of its functions is missing; what was logged. *>
excuse MISSING_VULKAN;
// c3fmt on

alias VkResult = int;
alias VkFlags = uint;
alias VkBool32 = uint;
alias VkDeviceSize = ulong;
alias VkInstance = void*;
alias VkPhysicalDevice = void*;
alias VkDevice = void*;
alias VkQueue = void*;
alias VkCommandBuffer = void*;
alias VkCommandPool = ulong;
alias VkFence = ulong;
alias VkSemaphore = ulong;
alias VkBuffer = ulong;
alias VkImage = ulong;
alias VkImageView = ulong;
alias VkDeviceMemory = ulong;
alias VkSampler = ulong;
alias VkDescriptorSetLayout = ulong;
alias VkDescriptorPool = ulong;
alias VkDescriptorSet = ulong;
alias VkPipelineLayout = ulong;
alias VkPipeline = ulong;
alias VkRenderPass = ulong;
alias VkFramebuffer = ulong;
alias VkShaderModule = ulong;
alias VkSurfaceKHR = ulong;
alias VkSwapchainKHR = ulong;

const VkResult SUCCESS = 0;
const VkResult SUBOPTIMAL_KHR = 1000001003;
const VkResult ERROR_OUT_OF_DATE_KHR = -1000001004;
const uint API_VERSION_1_1 = (1 << 22) | (1 << 12);
const uint QUEUE_FAMILY_IGNORED = ~0u;
const uint SUBPASS_EXTERNAL = ~0u;
const ulong WHOLE_SIZE = ~0ul;

// VkStructureType
const int STRUCTURE_TYPE_APPLICATION_INFO = 0;
const int STRUCTURE_TYPE_INSTANCE_CREATE_INFO = 1;
const VkFlags INSTANCE_CREATE_ENUMERATE_PORTABILITY = 0x1;
const int STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO = 2;
const int STRUCTURE_TYPE_DEVICE_CREATE_INFO = 3;
const int STRUCTURE_TYPE_SUBMIT_INFO = 4;
const int STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO = 5;
const int STRUCTURE_TYPE_FENCE_CREATE_INFO = 8;
const int STRUCTURE_TYPE_BUFFER_CREATE_INFO = 12;
const int STRUCTURE_TYPE_IMAGE_CREATE_INFO = 14;
const int STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO = 15;
const int STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO = 16;
const int STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO = 18;
const int STRUCTURE_TYPE_PIPELINE_VERTEX_INPUT_STATE_CREATE_INFO = 19;
const int STRUCTURE_TYPE_PIPELINE_INPUT_ASSEMBLY_STATE_CREATE_INFO = 20;
const int STRUCTURE_TYPE_PIPELINE_VIEWPORT_STATE_CREATE_INFO = 22;
const int STRUCTURE_TYPE_PIPELINE_RASTERIZATION_STATE_CREATE_INFO = 23;
const int STRUCTURE_TYPE_PIPELINE_MULTISAMPLE_STATE_CREATE_INFO = 24;
const int STRUCTURE_TYPE_PIPELINE_COLOR_BLEND_STATE_CREATE_INFO = 26;
const int STRUCTURE_TYPE_PIPELINE_DYNAMIC_STATE_CREATE_INFO = 27;
const int STRUCTURE_TYPE_GRAPHICS_PIPELINE_CREATE_INFO = 28;
const int STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO = 30;
const int STRUCTURE_TYPE_SAMPLER_CREATE_INFO = 31;
const int STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO = 32;
const int STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO = 33;
const int STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO = 34;
const int STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET = 35;
const int STRUCTURE_TYPE_FRAMEBUFFER_CREATE_INFO = 37;
const int STRUCTURE_TYPE_RENDER_PASS_CREATE_INFO = 38;
const int STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO = 39;
const int STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO = 40;
const int STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO = 42;
const int STRUCTURE_TYPE_RENDER_PASS_BEGIN_INFO = 43;
const int STRUCTURE_TYPE_IMAGE_MEMORY_BARRIER = 45;
const int STRUCTURE_TYPE_MEMORY_BARRIER = 46;
const int STRUCTURE_TYPE_SEMAPHORE_CREATE_INFO = 9;
const int STRUCTURE_TYPE_SWAPCHAIN_CREATE_INFO_KHR = 1000001000;
const int STRUCTURE_TYPE_PRESENT_INFO_KHR = 1000001001;
const int STRUCTURE_TYPE_XLIB_SURFACE_CREATE_INFO_KHR = 1000004000;
const int STRUCTURE_TYPE_WIN32_SURFACE_CREATE_INFO_KHR = 1000009000;

// VkFormat
const int FORMAT_R8_UNORM = 9;
const int FORMAT_R8G8B8A8_UNORM = 37;
const int FORMAT_B8G8R8A8_UNORM = 44;
const int FORMAT_R32G32B32A32_SFLOAT = 109;

// VkImageLayout
const int IMAGE_LAYOUT_UNDEFINED = 0;
const int IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL = 2;
const int IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL = 5;
const int IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL = 6;
const int IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL = 7;
const int IMAGE_LAYOUT_PRESENT_SRC_KHR = 1000001002;

// VkDescriptorType
const int DESCRIPTOR_TYPE_SAMPLER = 0;
const int DESCRIPTOR_TYPE_SAMPLED_IMAGE = 2;
const int DESCRIPTOR_TYPE_UNIFORM_BUFFER = 6;

// VkShaderStageFlagBits
const VkFlags SHADER_STAGE_VERTEX = 0x1;
const VkFlags SHADER_STAGE_FRAGMENT = 0x10;

// VkBufferUsageFlagBits
const VkFlags BUFFER_USAGE_TRANSFER_SRC = 0x1;
const VkFlags BUFFER_USAGE_TRANSFER_DST = 0x2;
const VkFlags BUFFER_USAGE_UNIFORM_BUFFER = 0x10;
const VkFlags BUFFER_USAGE_VERTEX_BUFFER = 0x80;

// VkImageUsageFlagBits
const VkFlags IMAGE_USAGE_TRANSFER_SRC = 0x1;
const VkFlags IMAGE_USAGE_TRANSFER_DST = 0x2;
const VkFlags IMAGE_USAGE_SAMPLED = 0x4;
const VkFlags IMAGE_USAGE_COLOR_ATTACHMENT = 0x10;

// VkMemoryPropertyFlagBits
const VkFlags MEMORY_PROPERTY_DEVICE_LOCAL = 0x1;
const VkFlags MEMORY_PROPERTY_HOST_VISIBLE = 0x2;
const VkFlags MEMORY_PROPERTY_HOST_COHERENT = 0x4;

const VkFlags QUEUE_GRAPHICS = 0x1;
const VkFlags COMMAND_POOL_CREATE_RESET_COMMAND_BUFFER = 0x2;
const VkFlags COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT = 0x1;
const VkFlags FENCE_CREATE_SIGNALED = 0x1;
const VkFlags IMAGE_ASPECT_COLOR = 0x1;
const VkFlags COLOR_COMPONENT_RGBA = 0xF;

// VkPipelineStageFlagBits
const VkFlags PIPELINE_STAGE_TOP_OF_PIPE = 0x1;
const VkFlags PIPELINE_STAGE_FRAGMENT_SHADER = 0x80;
const VkFlags PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT = 0x400;
const VkFlags PIPELINE_STAGE_TRANSFER = 0x1000;
const VkFlags PIPELINE_STAGE_HOST = 0x4000;

// VkAccessFlagBits
const VkFlags ACCESS_SHADER_READ = 0x20;
const VkFlags ACCESS_COLOR_ATTACHMENT_WRITE = 0x100;
const VkFlags ACCESS_TRANSFER_READ = 0x800;
const VkFlags ACCESS_TRANSFER_WRITE = 0x1000;
const VkFlags ACCESS_HOST_READ = 0x2000;

// other enums, by the names of their types in vulkan_core.h
const int IMAGE_TYPE_2D = 1;
const int IMAGE_VIEW_TYPE_2D = 1;
const int SAMPLE_COUNT_1 = 1;
const int IMAGE_TILING_OPTIMAL = 0;
const int SHARING_MODE_EXCLUSIVE = 0;
const int FILTER_LINEAR = 1;
const int SAMPLER_MIPMAP_MODE_NEAREST = 0;
const int SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE = 2;
const int ATTACHMENT_LOAD_OP_CLEAR = 1;
const int ATTACHMENT_LOAD_OP_DONT_CARE = 2;
const int ATTACHMENT_STORE_OP_STORE = 0;
const int ATTACHMENT_STORE_OP_DONT_CARE = 1;
const int PIPELINE_BIND_POINT_GRAPHICS = 0;
const int VERTEX_INPUT_RATE_INSTANCE = 1;
const int PRIMITIVE_TOPOLOGY_TRIANGLE_STRIP = 4;
const int POLYGON_MODE_FILL = 0;
const int BLEND_FACTOR_ONE = 1;
const int BLEND_FACTOR_SRC_ALPHA = 6;
const int BLEND_FACTOR_ONE_MINUS_SRC_ALPHA = 7;
const int BLEND_OP_ADD = 0;
const int DYNAMIC_STATE_VIEWPORT = 0;
const int DYNAMIC_STATE_SCISSOR = 1;
const int COMMAND_BUFFER_LEVEL_PRIMARY = 0;
const int SUBPASS_CONTENTS_INLINE = 0;
const int COLOR_SPACE_SRGB_NONLINEAR_KHR = 0;
const int PRESENT_MODE_FIFO_KHR = 2;
// VkCompositeAlphaFlagBitsKHR
const VkFlags COMPOSITE_ALPHA_OPAQUE_KHR = 0x1;
const VkFlags COMPOSITE_ALPHA_PRE_MULTIPLIED_KHR = 0x2;
const VkFlags COMPOSITE_ALPHA_POST_MULTIPLIED_KHR = 0x4;
const VkFlags COMPOSITE_ALPHA_INHERIT_KHR = 0x8;

struct VkExtent2D {
	uint width, height;
}

struct VkExtent3D {
	uint width, height, depth;
}

struct VkOffset2D {
	int x, y;
}

struct VkOffset3D {
	int x, y, z;
}

struct VkRect2D {
	VkOffset2D offset;
	VkExtent2D extent;
}

struct VkApplicationInfo {
	int s_type;
	void* next;
	ZString application_name;
	uint application_version;
	ZString engine_name;
	uint engine_version;
	uint api_version;
}

struct VkInstanceCreateInfo {
	int s_type;
	void* next;
	VkFlags flags;
	VkApplicationInfo* application_info;
	uint enabled_layer_count;
	ZString* enabled_layer_names;
	uint enabled_extension_count;
	ZString* enabled_extension_names;
}

<* The leading fields of VkPhysicalDeviceProperties; `rest` covers the limits and sparse properties. *>
struct VkPhysicalDeviceProperties {
	uint api_version;
	uint driver_version;
	uint vendor_id;
	uint device_id;
	int device_type;
	char[256] device_name;
	char[16] pipeline_cache_uuid;
	ulong[256] rest;
}

struct VkQueueFamilyProperties {
	VkFlags queue_flags;
	uint queue_count;
	uint timestamp_valid_bits;
	VkExtent3D min_image_transfer_granularity;
}

struct VkMemoryType {
	VkFlags property_flags;
	uint heap_index;
}

struct VkMemoryHeap {
	VkDeviceSize size;
	VkFlags flags;
}

struct VkPhysicalDeviceMemoryProperties {
	uint memory_type_count;
	VkMemoryType[32] memory_types;
	uint memory_heap_count;
	VkMemoryHeap[16] memory_heaps;
}

struct VkDeviceQueueCreateInfo {
	int s_type;
	void* next;
	VkFlags flags;
	uint queue_family_index;
	uint queue_count;
	float* queue_priorities;
}

struct VkDeviceCreateInfo {
	int s_type;
	void* next;
	VkFlags flags;
	uint queue_create_info_count;
	VkDeviceQueueCreateInfo* queue_create_infos;
	uint enabled_layer_count;
	ZString* enabled_layer_names;
	uint enabled_extension_count;
	ZString* enabled_extension_names;
	void* enabled_features;
}

struct VkCommandPoolCreateInfo {
	int s_type;
	void* next;
	VkFlags flags;
	uint queue_family_index;
}

struct VkCommandBufferAllocateInfo {
	int s_type;
	void* next;
	VkCommandPool command_pool;
	int level;
	uint command_buffer_count;
}

struct VkCommandBufferBeginInfo {
	int s_type;
	void* next;
	VkFlags flags;
	void* inheritance_info;
}

struct VkFenceCreateInfo {
	int s_type;
	void* next;
	VkFlags flags;
}

struct VkSubmitInfo {
	int s_type;
	void* next;
	uint wait_semaphore_count;
	VkSemaphore* wait_semaphores;
	VkFlags* wait_dst_stage_mask;
	uint command_buffer_count;
	VkCommandBuffer* command_buffers;
	uint signal_semaphore_count;
	VkSemaphore* signal_semaphores;
}

struct VkBufferCreateInfo {
	int s_type;
	void* next;
	VkFlags flags;
	VkDeviceSize size;
	VkFlags usage;
	int sharing_mode;
	uint queue_family_index_count;
	uint* queue_family_indices;
}

struct VkMemoryRequirements {
	VkDeviceSize size;
	VkDeviceSize alignment;
	uint memory_type_bits;
}

struct VkMemoryAllocateInfo {
	int s_type;
	void* next;
	VkDeviceSize allocation_size;
	uint memory_type_index;
}

struct VkImageCreateInfo {
	int s_type;
	void* next;
	VkFlags flags;
	int image_type;
	int format;
	VkExtent3D extent;
	uint mip_levels;
	uint array_layers;
	int samples;
	int tiling;
	VkFlags usage;
	int sharing_mode;
	uint queue_family_index_count;
	uint* queue_family_indices;
	int initial_layout;
}

struct VkImageSubresourceRange {
	VkFlags aspect_mask;
	uint base_mip_level;
	uint level_count;
	uint base_array_layer;
	uint layer_count;
}

struct VkImageSubresourceLayers {
	VkFlags aspect_mask;
	uint mip_level;
	uint base_array_layer;
	uint layer_count;
}

struct VkImageViewCreateInfo {
	int s_type;
	void* next;
	VkFlags flags;
	VkImage image;
	int view_type;
	int format;
	int[4] components; // VkComponentMapping; 0 = identity
	VkImageSubresourceRange subresource_range;
}

struct VkSamplerCreateInfo {
	int s_type;
	void* next;
	VkFlags flags;
	int mag_filter;
	int min_filter;
	int mipmap_mode;
	int address_mode_u;
	int address_mode_v;
	int address_mode_w;
	float mip_lod_bias;
	VkBool32 anisotropy_enable;
	float max_anisotropy;
	VkBool32 compare_enable;
	int compare_op;
	float min_lod;
	float max_lod;
	int border_color;
	VkBool32 unnormalized_coordinates;
}

struct VkDescriptorSetLayoutBinding {
	uint binding;
	int descriptor_type;
	uint descriptor_count;
	VkFlags stage_flags;
	VkSampler* immutable_samplers;
}

struct VkDescriptorSetLayoutCreateInfo {
	int s_type;
	void* next;
	VkFlags flags;
	uint binding_count;
	VkDescriptorSetLayoutBinding* bindings;
}

struct VkPipelineLayoutCreateInfo {
	int s_type;
	void* next;
	VkFlags flags;
	uint set_layout_count;
	VkDescriptorSetLayout* set_layouts;
	uint push_constant_range_count;
	void* push_constant_ranges;
}

struct VkDescriptorPoolSize {
	int type;
	uint descriptor_count;
}

struct VkDescriptorPoolCreateInfo {
	int s_type;
	void* next;
	VkFlags flags;
	uint max_sets;
	uint pool_size_count;
	VkDescriptorPoolSize* pool_sizes;
}

struct VkDescriptorSetAllocateInfo {
	int s_type;
	void* next;
	VkDescriptorPool descriptor_pool;
	uint descriptor_set_count;
	VkDescriptorSetLayout* set_layouts;
}

struct VkDescriptorBufferInfo {
	VkBuffer buffer;
	VkDeviceSize offset;
	VkDeviceSize range;
}

struct VkDescriptorImageInfo {
	VkSampler sampler;
	VkImageView image_view;
	int image_layout;
}

struct VkWriteDescriptorSet {
	int s_type;
	void* next;
	VkDescriptorSet dst_set;
	uint dst_binding;
	uint dst_array_element;
	uint descriptor_count;
	int descriptor_type;
	VkDescriptorImageInfo* image_info;
	VkDescriptorBufferInfo* buffer_info;
	void* texel_buffer_view;
}

struct VkAttachmentDescription {
	VkFlags flags;
	int format;
	int samples;
	int load_op;
	int store_op;
	int stencil_load_op;
	int stencil_store_op;
	int initial_layout;
	int final_layout;
}

struct VkAttachmentReference {
	uint attachment;
	int layout;
}

struct VkSubpassDescription {
	VkFlags flags;
	int pipeline_bind_point;
	uint input_attachment_count;
	VkAttachmentReference* input_attachments;
	uint color_attachment_count;
	VkAttachmentReference* color_attachments;
	VkAttachmentReference* resolve_attachments;
	VkAttachmentReference* depth_stencil_attachment;
	uint preserve_attachment_count;
	uint* preserve_attachments;
}

struct VkSubpassDependency {
	uint src_subpass;
	uint dst_subpass;
	VkFlags src_stage_mask;
	VkFlags dst_stage_mask;
	VkFlags src_access_mask;
	VkFlags dst_access_mask;
	VkFlags dependency_flags;
}

struct VkRenderPassCreateInfo {
	int s_type;
	void* next;
	VkFlags flags;
	uint attachment_count;
	VkAttachmentDescription* attachments;
	uint subpass_count;
	VkSubpassDescription* subpasses;
	uint dependency_count;
	VkSubpassDependency* dependencies;
}

struct VkFramebufferCreateInfo {
	int s_type;
	void* next;
	VkFlags flags;
	VkRenderPass render_pass;
	uint attachment_count;
	VkImageView* attachments;
	uint width;
	uint height;
	uint layers;
}

struct VkShaderModuleCreateInfo {
	int s_type;
	void* next;
	VkFlags flags;
	usz code_size;
	uint* code;
}

struct VkPipelineShaderStageCreateInfo {
	int s_type;
	void* next;
	VkFlags flags;
	VkFlags stage;
	VkShaderModule shader_module;
	ZString name;
	void* specialization_info;
}

struct VkVertexInputBindingDescription {
	uint binding;
	uint stride;
	int input_rate;
}

struct VkVertexInputAttributeDescription {
	uint location;
	uint binding;
	int format;
	uint offset;
}

struct VkPipelineVertexInputStateCreateInfo {
	int s_type;
	void* next;
	VkFlags flags;
	uint vertex_binding_description_count;
	VkVertexInputBindingDescription* vertex_binding_descriptions;
	uint vertex_attribute_description_count;
	VkVertexInputAttributeDescription* vertex_attribute_descriptions;
}

struct VkPipelineInputAssemblyStateCreateInfo {
	int s_type;
	void* next;
	VkFlags flags;
	int topology;
	VkBool32 primitive_restart_enable;
}

struct VkPipelineViewportStateCreateInfo {
	int s_type;
	void* next;
	VkFlags flags;
	uint viewport_count;
	VkViewport* viewports;
	uint scissor_count;
	VkRect2D* scissors;
}

struct VkPipelineRasterizationStateCreateInfo {
	int s_type;
	void* next;
	VkFlags flags;
	VkBool32 depth_clamp_enable;
	VkBool32 rasterizer_discard_enable;
	int polygon_mode;
	VkFlags cull_mode;
	int front_face;
	VkBool32 depth_bias_enable;
	float depth_bias_constant_factor;
	float depth_bias_clamp;
	float depth_bias_slope_factor;
	float line_width;
}

struct VkPipelineMultisampleStateCreateInfo {
	int s_type;
	void* next;
	VkFlags flags;
	int rasterization_samples;
	VkBool32 sample_shading_enable;
	float min_sample_shading;
	uint* sample_mask;
	VkBool32 alpha_to_coverage_enable;
	VkBool32 alpha_to_one_enable;
}

struct VkPipelineColorBlendAttachmentState {
	VkBool32 blend_enable;
	int src_color_blend_factor;
	int dst_color_blend_factor;
	int color_blend_op;
	int src_alpha_blend_factor;
	int dst_alpha_blend_factor;
	int alpha_blend_op;
	VkFlags color_write_mask;
}

struct VkPipelineColorBlendStateCreateInfo {
	int s_type;
	void* next;
	VkFlags flags;
	VkBool32 logic_op_enable;
	int logic_op;
	uint attachment_count;
	VkPipelineColorBlendAttachmentState* attachments;
	float[4] blend_constants;
}

struct VkPipelineDynamicStateCreateInfo {
	int s_type;
	void* next;
	VkFlags flags;
	uint dynamic_state_count;
	int* dynamic_states;
}

struct VkGraphicsPipelineCreateInfo {
	int s_type;
	void* next;
	VkFlags flags;
	uint stage_count;
	VkPipelineShaderStageCreateInfo* stages;
	VkPipelineVertexInputStateCreateInfo* vertex_input_state;
	VkPipelineInputAssemblyStateCreateInfo* input_assembly_state;
	void* tessellation_state;
	VkPipelineViewportStateCreateInfo* viewport_state;
	VkPipelineRasterizationStateCreateInfo* rasterization_state;
	VkPipelineMultisampleStateCreateInfo* multisample_state;
	void* depth_stencil_state;
	VkPipelineColorBlendStateCreateInfo* color_blend_state;
	VkPipelineDynamicStateCreateInfo* dynamic_state;
	VkPipelineLayout layout;
	VkRenderPass render_pass;
	uint subpass;
	VkPipeline base_pipeline_handle;
	int base_pipeline_index;
}

<* VkClearValue as a color. *>
struct VkClearValue {
	float[4] color;
}

struct VkRenderPassBeginInfo {
	int s_type;
	void* next;
	VkRenderPass render_pass;
	VkFramebuffer framebuffer;
	VkRect2D render_area;
	uint clear_value_count;
	VkClearValue* clear_values;
}

struct VkSemaphoreCreateInfo {
	int s_type;
	void* next;
	VkFlags flags;
}

struct VkSurfaceCapabilitiesKHR {
	uint min_image_count;
	uint max_image_count;
	VkExtent2D current_extent;
	VkExtent2D min_image_extent;
	VkExtent2D max_image_extent;
	uint max_image_array_layers;
	VkFlags supported_transforms;
	VkFlags current_transform;
	VkFlags supported_composite_alpha;
	VkFlags supported_usage_flags;
}

struct VkSurfaceFormatKHR {
	int format;
	int color_space;
}

struct VkSwapchainCreateInfoKHR {
	int s_type;
	void* next;
	VkFlags flags;
	VkSurfaceKHR surface;
	uint min_image_count;
	int image_format;
	int image_color_space;
	VkExtent2D image_extent;
	uint image_array_layers;
	VkFlags image_usage;
	int image_sharing_mode;
	uint queue_family_index_count;
	uint* queue_family_indices;
	VkFlags pre_transform;
	VkFlags composite_alpha;
	int present_mode;
	VkBool32 clipped;
	VkSwapchainKHR old_swapchain;
}

struct VkPresentInfoKHR {
	int s_type;
	void* next;
	uint wait_semaphore_count;
	VkSemaphore* wait_semaphores;
	uint swapchain_count;
	VkSwapchainKHR* swapchains;
	uint* image_indices;
	VkResult* results;
}

<* From vulkan_xlib.h; `display` is an Xlib Display*, `window` an X11 Window. *>
struct VkXlibSurfaceCreateInfoKHR {
	int s_type;
	void* next;
	VkFlags flags;
	void* display;
	CULong window;
}

<* From vulkan_win32.h; `instance` is the module's HINSTANCE, `window` its HWND. *>
struct VkWin32SurfaceCreateInfoKHR {
	int s_type;
	void* next;
	VkFlags flags;
	void* instance;
	void* window;
}

struct VkViewport {
	float x, y, width, height;
	float min_depth, max_depth;
}

struct VkMemoryBarrier {
	int s_type;
	void* next;
	VkFlags src_access_mask;
	VkFlags dst_access_mask;
}

struct VkImageMemoryBarrier {
	int s_type;
	void* next;
	VkFlags src_access_mask;
	VkFlags dst_access_mask;
	int old_layout;
	int new_layout;
	uint src_queue_family_index;
	uint dst_queue_family_index;
	VkImage image;
	VkImageSubresourceRange subresource_range;
}

struct VkBufferImageCopy {
	VkDeviceSize buffer_offset;
	uint buffer_row_length;
	uint buffer_image_height;
	VkImageSubresourceLayers image_subresource;
	VkOffset3D image_offset;
	VkExtent3D image_extent;
}

alias PfnGetInstanceProcAddr = fn void*(VkInstance, ZString);
alias PfnCreateInstance = fn VkResult(VkInstanceCreateInfo*, void*, VkInstance*);
alias PfnDestroyInstance = fn void(VkInstance, void*);
alias PfnEnumeratePhysicalDevices = fn VkResult(VkInstance, uint*, VkPhysicalDevice*);
alias PfnGetPhysicalDeviceProperties = fn void(VkPhysicalDevice, VkPhysicalDeviceProperties*);
alias PfnGetPhysicalDeviceQueueFamilyProperties = fn void(VkPhysicalDevice, uint*, VkQueueFamilyProperties*);
alias PfnGetPhysicalDeviceMemoryProperties = fn void(VkPhysicalDevice, VkPhysicalDeviceMemoryProperties*);
alias PfnCreateDevice = fn VkResult(VkPhysicalDevice, VkDeviceCreateInfo*, void*, VkDevice*);
alias PfnDestroyDevice = fn void(VkDevice, void*);
alias PfnGetDeviceQueue = fn void(VkDevice, uint, uint, VkQueue*);
alias PfnDeviceWaitIdle = fn VkResult(VkDevice);
alias PfnQueueSubmit = fn VkResult(VkQueue, uint, VkSubmitInfo*, VkFence);
alias PfnQueueWaitIdle = fn VkResult(VkQueue);
alias PfnCreateCommandPool = fn VkResult(VkDevice, VkCommandPoolCreateInfo*, void*, VkCommandPool*);
alias PfnDestroyCommandPool = fn void(VkDevice, VkCommandPool, void*);
alias PfnAllocateCommandBuffers = fn VkResult(VkDevice, VkCommandBufferAllocateInfo*, VkCommandBuffer*);
alias PfnBeginCommandBuffer = fn VkResult(VkCommandBuffer, VkCommandBufferBeginInfo*);
alias PfnEndCommandBuffer = fn VkResult(VkCommandBuffer);
alias PfnCreateFence = fn VkResult(VkDevice, VkFenceCreateInfo*, void*, VkFence*);
alias PfnDestroyFence = fn void(VkDevice, VkFence, void*);
alias PfnWaitForFences = fn VkResult(VkDevice, uint, VkFence*, VkBool32, ulong);
alias PfnResetFences = fn VkResult(VkDevice, uint, VkFence*);
alias PfnCreateBuffer = fn VkResult(VkDevice, VkBufferCreateInfo*, void*, VkBuffer*);
alias PfnDestroyBuffer = fn void(VkDevice, VkBuffer, void*);
alias PfnGetBufferMemoryRequirements = fn void(VkDevice, VkBuffer, VkMemoryRequirements*);
alias PfnAllocateMemory = fn VkResult(VkDevice, VkMemoryAllocateInfo*, void*, VkDeviceMemory*);
alias PfnFreeMemory = fn void(VkDevice, VkDeviceMemory, void*);
alias PfnBindBufferMemory = fn VkResult(VkDevice, VkBuffer, VkDeviceMemory, VkDeviceSize);
alias PfnMapMemory = fn VkResult(VkDevice, VkDeviceMemory, VkDeviceSize, VkDeviceSize, VkFlags, void**);
alias PfnUnmapMemory = fn void(VkDevice, VkDeviceMemory);
alias PfnCreateImage = fn VkResult(VkDevice, VkImageCreateInfo*, void*, VkImage*);
alias PfnDestroyImage = fn void(VkDevice, VkImage, void*);
alias PfnGetImageMemoryRequirements = fn void(VkDevice, VkImage, VkMemoryRequirements*);
alias PfnBindImageMemory = fn VkResult(VkDevice, VkImage, VkDeviceMemory, VkDeviceSize);
alias PfnCreateImageView = fn VkResult(VkDevice, VkImageViewCreateInfo*, void*, VkImageView*);
alias PfnDestroyImageView = fn void(VkDevice, VkImageView, void*);
alias PfnCreateSampler = fn VkResult(VkDevice, VkSamplerCreateInfo*, void*, VkSampler*);
alias PfnDestroySampler = fn void(VkDevice, VkSampler, void*);
alias PfnCreateDescriptorSetLayout = fn VkResult(
	VkDevice,
	VkDescriptorSetLayoutCreateInfo*,
	void*,
	VkDescriptorSetLayout*
);
alias PfnDestroyDescriptorSetLayout = fn void(VkDevice, VkDescriptorSetLayout, void*);
alias PfnCreatePipelineLayout = fn VkResult(VkDevice, VkPipelineLayoutCreateInfo*, void*, VkPipelineLayout*);
alias PfnDestroyPipelineLayout = fn void(VkDevice, VkPipelineLayout, void*);
alias PfnCreateDescriptorPool = fn VkResult(VkDevice, VkDescriptorPoolCreateInfo*, void*, VkDescriptorPool*);
alias PfnDestroyDescriptorPool = fn void(VkDevice, VkDescriptorPool, void*);
alias PfnAllocateDescriptorSets = fn VkResult(VkDevice, VkDescriptorSetAllocateInfo*, VkDescriptorSet*);
alias PfnUpdateDescriptorSets = fn void(VkDevice, uint, VkWriteDescriptorSet*, uint, void*);
alias PfnCreateRenderPass = fn VkResult(VkDevice, VkRenderPassCreateInfo*, void*, VkRenderPass*);
alias PfnDestroyRenderPass = fn void(VkDevice, VkRenderPass, void*);
alias PfnCreateFramebuffer = fn VkResult(VkDevice, VkFramebufferCreateInfo*, void*, VkFramebuffer*);
alias PfnDestroyFramebuffer = fn void(VkDevice, VkFramebuffer, void*);
alias PfnCreateShaderModule = fn VkResult(VkDevice, VkShaderModuleCreateInfo*, void*, VkShaderModule*);
alias PfnDestroyShaderModule = fn void(VkDevice, VkShaderModule, void*);
alias PfnCreateGraphicsPipelines = fn VkResult(
	VkDevice,
	ulong,
	uint,
	VkGraphicsPipelineCreateInfo*,
	void*,
	VkPipeline*
);
alias PfnDestroyPipeline = fn void(VkDevice, VkPipeline, void*);
alias PfnCmdBeginRenderPass = fn void(VkCommandBuffer, VkRenderPassBeginInfo*, int);
alias PfnCmdEndRenderPass = fn void(VkCommandBuffer);
alias PfnCmdBindPipeline = fn void(VkCommandBuffer, int, VkPipeline);
alias PfnCmdBindDescriptorSets = fn void(
	VkCommandBuffer,
	int,
	VkPipelineLayout,
	uint,
	uint,
	VkDescriptorSet*,
	uint,
	uint*
);
alias PfnCmdBindVertexBuffers = fn void(VkCommandBuffer, uint, uint, VkBuffer*, VkDeviceSize*);
alias PfnCmdSetViewport = fn void(VkCommandBuffer, uint, uint, VkViewport*);
alias PfnCmdSetScissor = fn void(VkCommandBuffer, uint, uint, VkRect2D*);
alias PfnCmdDraw = fn void(VkCommandBuffer, uint, uint, uint, uint);
alias PfnCmdPipelineBarrier = fn void(
	VkCommandBuffer,
	VkFlags,
	VkFlags,
	VkFlags,
	uint,
	VkMemoryBarrier*,
	uint,
	void*,
	uint,
	VkImageMemoryBarrier*
);
alias PfnCmdCopyBufferToImage = fn void(VkCommandBuffer, VkBuffer, VkImage, int, uint, VkBufferImageCopy*);
alias PfnCmdCopyImageToBuffer = fn void(VkCommandBuffer, VkImage, int, VkBuffer, uint, VkBufferImageCopy*);
alias PfnCreateSemaphore = fn VkResult(VkDevice, VkSemaphoreCreateInfo*, void*, VkSemaphore*);
alias PfnDestroySemaphore = fn void(VkDevice, VkSemaphore, void*);
alias PfnDestroySurfaceKHR = fn void(VkInstance, VkSurfaceKHR, void*);
alias PfnGetPhysicalDeviceSurfaceSupportKHR = fn VkResult(VkPhysicalDevice, uint, VkSurfaceKHR, VkBool32*);
alias PfnGetPhysicalDeviceSurfaceCapabilitiesKHR = fn VkResult(
	VkPhysicalDevice,
	VkSurfaceKHR,
	VkSurfaceCapabilitiesKHR*
);
alias PfnGetPhysicalDeviceSurfaceFormatsKHR = fn VkResult(VkPhysicalDevice, VkSurfaceKHR, uint*, VkSurfaceFormatKHR*);
alias PfnCreateSwapchainKHR = fn VkResult(VkDevice, VkSwapchainCreateInfoKHR*, void*, VkSwapchainKHR*);
alias PfnDestroySwapchainKHR = fn void(VkDevice, VkSwapchainKHR, void*);
alias PfnGetSwapchainImagesKHR = fn VkResult(VkDevice, VkSwapchainKHR, uint*, VkImage*);
alias PfnAcquireNextImageKHR = fn VkResult(VkDevice, VkSwapchainKHR, ulong, VkSemaphore, VkFence, uint*);
alias PfnQueuePresentKHR = fn VkResult(VkQueue, VkPresentInfoKHR*);
alias PfnCreateXlibSurfaceKHR = fn VkResult(VkInstance, VkXlibSurfaceCreateInfoKHR*, void*, VkSurfaceKHR*);
alias PfnCreateWin32SurfaceKHR = fn VkResult(VkInstance, VkWin32SurfaceCreateInfoKHR*, void*, VkSurfaceKHR*);

DylibHandle library @private;
bool loaded @private; // every function was found; a load that failed halfway is tried again
PfnGetInstanceProcAddr get_instance_proc_addr;
PfnCreateInstance create_instance;
PfnDestroyInstance destroy_instance;
PfnEnumeratePhysicalDevices enumerate_physical_devices;
PfnGetPhysicalDeviceProperties get_physical_device_properties;
PfnGetPhysicalDeviceQueueFamilyProperties get_physical_device_queue_family_properties;
PfnGetPhysicalDeviceMemoryProperties get_physical_device_memory_properties;
PfnCreateDevice create_device;
PfnDestroyDevice destroy_device;
PfnGetDeviceQueue get_device_queue;
PfnDeviceWaitIdle device_wait_idle;
PfnQueueSubmit queue_submit;
PfnQueueWaitIdle queue_wait_idle;
PfnCreateCommandPool create_command_pool;
PfnDestroyCommandPool destroy_command_pool;
PfnAllocateCommandBuffers allocate_command_buffers;
PfnBeginCommandBuffer begin_command_buffer;
PfnEndCommandBuffer end_command_buffer;
PfnCreateFence create_fence;
PfnDestroyFence destroy_fence;
PfnWaitForFences wait_for_fences;
PfnResetFences reset_fences;
PfnCreateBuffer create_buffer;
PfnDestroyBuffer destroy_buffer;
PfnGetBufferMemoryRequirements get_buffer_memory_requirements;
PfnAllocateMemory allocate_memory;
PfnFreeMemory free_memory;
PfnBindBufferMemory bind_buffer_memory;
PfnMapMemory map_memory;
PfnUnmapMemory unmap_memory;
PfnCreateImage create_image;
PfnDestroyImage destroy_image;
PfnGetImageMemoryRequirements get_image_memory_requirements;
PfnBindImageMemory bind_image_memory;
PfnCreateImageView create_image_view;
PfnDestroyImageView destroy_image_view;
PfnCreateSampler create_sampler;
PfnDestroySampler destroy_sampler;
PfnCreateDescriptorSetLayout create_descriptor_set_layout;
PfnDestroyDescriptorSetLayout destroy_descriptor_set_layout;
PfnCreatePipelineLayout create_pipeline_layout;
PfnDestroyPipelineLayout destroy_pipeline_layout;
PfnCreateDescriptorPool create_descriptor_pool;
PfnDestroyDescriptorPool destroy_descriptor_pool;
PfnAllocateDescriptorSets allocate_descriptor_sets;
PfnUpdateDescriptorSets update_descriptor_sets;
PfnCreateRenderPass create_render_pass;
PfnDestroyRenderPass destroy_render_pass;
PfnCreateFramebuffer create_framebuffer;
PfnDestroyFramebuffer destroy_framebuffer;
PfnCreateShaderModule create_shader_module;
PfnDestroyShaderModule destroy_shader_module;
PfnCreateGraphicsPipelines create_graphics_pipelines;
PfnDestroyPipeline destroy_pipeline;
PfnCmdBeginRenderPass cmd_begin_render_pass;
PfnCmdEndRenderPass cmd_end_render_pass;
PfnCmdBindPipeline cmd_bind_pipeline;
PfnCmdBindDescriptorSets cmd_bind_descriptor_sets;
PfnCmdBindVertexBuffers cmd_bind_vertex_buffers;
PfnCmdSetViewport cmd_set_viewport;
PfnCmdSetScissor cmd_set_scissor;
PfnCmdDraw cmd_draw;
PfnCmdPipelineBarrier cmd_pipeline_barrier;
PfnCmdCopyBufferToImage cmd_copy_buffer_to_image;
PfnCmdCopyImageToBuffer cmd_copy_image_to_buffer;
PfnCreateSemaphore create_semaphore;
PfnDestroySemaphore destroy_semaphore;
PfnDestroySurfaceKHR destroy_surface;
PfnGetPhysicalDeviceSurfaceSupportKHR get_physical_device_surface_support;
PfnGetPhysicalDeviceSurfaceCapabilitiesKHR get_physical_device_surface_capabilities;
PfnGetPhysicalDeviceSurfaceFormatsKHR get_physical_device_surface_formats;
PfnCreateSwapchainKHR create_swapchain;
PfnDestroySwapchainKHR destroy_swapchain;
PfnGetSwapchainImagesKHR get_swapchain_images;
PfnAcquireNextImageKHR acquire_next_image;
PfnQueuePresentKHR queue_present;
PfnCreateXlibSurfaceKHR create_xlib_surface;
PfnCreateWin32SurfaceKHR create_win32_surface;

<* Open the system's Vulkan loader and get vkCreateInstance, once per process. Logs and fails when there is none. *>
fn void? load_loader() {
	if (loaded) return;
	DylibHandle? handle;
	$switch:
		$case $feat(WIN32):
			handle = os::dlopen_try("vulkan-1.dll");
		$case $feat(MACOS):
			// Homebrew's prefixes are not on the default search path
			handle = os::dlopen_try(
				"libvulkan.1.dylib"
			) ?? os::dlopen_try(
				"/opt/homebrew/lib/libvulkan.1.dylib"
			) ?? os::dlopen_try("/usr/local/lib/libvulkan.1.dylib");
		$default:
			handle = os::dlopen_try("libvulkan.so.1");
	$endswitch
	if (catch handle) {
		logging::error("no vulkan loader on this system");
		return MISSING_VULKAN~;
	}
	library = handle;
	get_instance_proc_addr = (PfnGetInstanceProcAddr)os::dlsym(handle, "vkGetInstanceProcAddr");
	if (!get_instance_proc_addr) {
		logging::error("the vulkan loader has no vkGetInstanceProcAddr");
		return MISSING_VULKAN~;
	}
	@load(create_instance, null, "vkCreateInstance")!;
	loaded = true;
}

<* Get every other function through `instance`; device functions dispatch through the loader's trampolines. *>
fn void? load_functions(VkInstance instance) {
	@load(destroy_instance, instance, "vkDestroyInstance")!;
	@load(enumerate_physical_devices, instance, "vkEnumeratePhysicalDevices")!;
	@load(get_physical_device_properties, instance, "vkGetPhysicalDeviceProperties")!;
	@load(get_physical_device_queue_family_properties, instance, "vkGetPhysicalDeviceQueueFamilyProperties")!;
	@load(get_physical_device_memory_properties, instance, "vkGetPhysicalDeviceMemoryProperties")!;
	@load(create_device, instance, "vkCreateDevice")!;
	@load(destroy_device, instance, "vkDestroyDevice")!;
	@load(get_device_queue, instance, "vkGetDeviceQueue")!;
	@load(device_wait_idle, instance, "vkDeviceWaitIdle")!;
	@load(queue_submit, instance, "vkQueueSubmit")!;
	@load(queue_wait_idle, instance, "vkQueueWaitIdle")!;
	@load(create_command_pool, instance, "vkCreateCommandPool")!;
	@load(destroy_command_pool, instance, "vkDestroyCommandPool")!;
	@load(allocate_command_buffers, instance, "vkAllocateCommandBuffers")!;
	@load(begin_command_buffer, instance, "vkBeginCommandBuffer")!;
	@load(end_command_buffer, instance, "vkEndCommandBuffer")!;
	@load(create_fence, instance, "vkCreateFence")!;
	@load(destroy_fence, instance, "vkDestroyFence")!;
	@load(wait_for_fences, instance, "vkWaitForFences")!;
	@load(reset_fences, instance, "vkResetFences")!;
	@load(create_buffer, instance, "vkCreateBuffer")!;
	@load(destroy_buffer, instance, "vkDestroyBuffer")!;
	@load(get_buffer_memory_requirements, instance, "vkGetBufferMemoryRequirements")!;
	@load(allocate_memory, instance, "vkAllocateMemory")!;
	@load(free_memory, instance, "vkFreeMemory")!;
	@load(bind_buffer_memory, instance, "vkBindBufferMemory")!;
	@load(map_memory, instance, "vkMapMemory")!;
	@load(unmap_memory, instance, "vkUnmapMemory")!;
	@load(create_image, instance, "vkCreateImage")!;
	@load(destroy_image, instance, "vkDestroyImage")!;
	@load(get_image_memory_requirements, instance, "vkGetImageMemoryRequirements")!;
	@load(bind_image_memory, instance, "vkBindImageMemory")!;
	@load(create_image_view, instance, "vkCreateImageView")!;
	@load(destroy_image_view, instance, "vkDestroyImageView")!;
	@load(create_sampler, instance, "vkCreateSampler")!;
	@load(destroy_sampler, instance, "vkDestroySampler")!;
	@load(create_descriptor_set_layout, instance, "vkCreateDescriptorSetLayout")!;
	@load(destroy_descriptor_set_layout, instance, "vkDestroyDescriptorSetLayout")!;
	@load(create_pipeline_layout, instance, "vkCreatePipelineLayout")!;
	@load(destroy_pipeline_layout, instance, "vkDestroyPipelineLayout")!;
	@load(create_descriptor_pool, instance, "vkCreateDescriptorPool")!;
	@load(destroy_descriptor_pool, instance, "vkDestroyDescriptorPool")!;
	@load(allocate_descriptor_sets, instance, "vkAllocateDescriptorSets")!;
	@load(update_descriptor_sets, instance, "vkUpdateDescriptorSets")!;
	@load(create_render_pass, instance, "vkCreateRenderPass")!;
	@load(destroy_render_pass, instance, "vkDestroyRenderPass")!;
	@load(create_framebuffer, instance, "vkCreateFramebuffer")!;
	@load(destroy_framebuffer, instance, "vkDestroyFramebuffer")!;
	@load(create_shader_module, instance, "vkCreateShaderModule")!;
	@load(destroy_shader_module, instance, "vkDestroyShaderModule")!;
	@load(create_graphics_pipelines, instance, "vkCreateGraphicsPipelines")!;
	@load(destroy_pipeline, instance, "vkDestroyPipeline")!;
	@load(cmd_begin_render_pass, instance, "vkCmdBeginRenderPass")!;
	@load(cmd_end_render_pass, instance, "vkCmdEndRenderPass")!;
	@load(cmd_bind_pipeline, instance, "vkCmdBindPipeline")!;
	@load(cmd_bind_descriptor_sets, instance, "vkCmdBindDescriptorSets")!;
	@load(cmd_bind_vertex_buffers, instance, "vkCmdBindVertexBuffers")!;
	@load(cmd_set_viewport, instance, "vkCmdSetViewport")!;
	@load(cmd_set_scissor, instance, "vkCmdSetScissor")!;
	@load(cmd_draw, instance, "vkCmdDraw")!;
	@load(cmd_pipeline_barrier, instance, "vkCmdPipelineBarrier")!;
	@load(cmd_copy_buffer_to_image, instance, "vkCmdCopyBufferToImage")!;
	@load(cmd_copy_image_to_buffer, instance, "vkCmdCopyImageToBuffer")!;
	@load(create_semaphore, instance, "vkCreateSemaphore")!;
	@load(destroy_semaphore, instance, "vkDestroySemaphore")!;
}

<*
 Get the functions of VK_KHR_surface and VK_KHR_swapchain through `instance`, created with those extensions; fails,
 after logging which one, when the loader lacks one.
*>
fn void? load_presentation(VkInstance instance) {
	@load(destroy_surface, instance, "vkDestroySurfaceKHR")!;
	@load(get_physical_device_surface_support, instance, "vkGetPhysicalDeviceSurfaceSupportKHR")!;
	@load(get_physical_device_surface_capabilities, instance, "vkGetPhysicalDeviceSurfaceCapabilitiesKHR")!;
	@load(get_physical_device_surface_formats, instance, "vkGetPhysicalDeviceSurfaceFormatsKHR")!;
	@load(create_swapchain, instance, "vkCreateSwapchainKHR")!;
	@load(destroy_swapchain, instance, "vkDestroySwapchainKHR")!;
	@load(get_swapchain_images, instance, "vkGetSwapchainImagesKHR")!;
	@load(acquire_next_image, instance, "vkAcquireNextImageKHR")!;
	@load(queue_present, instance, "vkQueuePresentKHR")!;
}

<* Get vkCreateXlibSurfaceKHR through `instance`, created with VK_KHR_xlib_surface. *>
fn void? load_xlib_surface(VkInstance instance) {
	@load(create_xlib_surface, instance, "vkCreateXlibSurfaceKHR")!;
}

<* Get vkCreateWin32SurfaceKHR through `instance`, created with VK_KHR_win32_surface. *>
fn void? load_win32_surface(VkInstance instance) {
	@load(create_win32_surface, instance, "vkCreateWin32SurfaceKHR")!;
}

macro void? @load(#function, VkInstance instance, ZString name) @private {
	void* address = get_instance_proc_addr(instance, name);
	if (!address) {
		logging::error("the vulkan loader has no %s", name);
		return MISSING_VULKAN~;
	}
	#function = ($Typeof(#function))address;
}
