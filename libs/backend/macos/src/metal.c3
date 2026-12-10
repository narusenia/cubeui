// Draws quads into a Metal texture; shared by the windows and headless rendering.
module qbui_macos;
import qbui, text, std::math, std::os::darwin::objc, std::collections::list, qbui_macos::shaders, qbui_macos::logging;

// c3fmt off: c3fmt 0.3.4 does not know `excuse` and indents it
<* A Metal call failed; what and why were logged. *>
excuse METAL_FAILED;
// c3fmt on


// Metal's enum values used here, from the Metal headers.
const ulong BLEND_ONE @private = 1;
const ulong BLEND_SOURCE_ALPHA @private = 4;
const ulong BLEND_ONE_MINUS_SOURCE_ALPHA @private = 5;
const ulong VERTEX_FORMAT_FLOAT4 @private = 31;
const ulong STEP_PER_INSTANCE @private = 2;
const ulong FILTER_LINEAR @private = 1;
const ulong LOAD_CLEAR @private = 2;
const ulong STORE_STORE @private = 1;
const ulong PRIMITIVE_TRIANGLE_STRIP @private = 4;
const ulong STORAGE_SHARED @private = 0;
const ulong TEXTURE_USAGE_SHADER_READ_RENDER_TARGET @private = 1 | 4;
const ulong STORAGE_PRIVATE @private = 2;
// the vertex buffer index of the quads; buffer 0 holds the viewport, as the generated MSL says
const ulong QUAD_BUFFER @private = 1;
// the texture and sampler index of an effect's content, after the two atlases
const ulong CONTENT_TEXTURE @private = 2;

<* Effects drawn in one frame; the content of those past it is drawn without them. *>
const int LAYERS = 4;

<* Metal's MTLClearColor. *>
struct MtlClearColor {
	double r, g, b, a;
}

<* Metal's MTLRegion. *>
struct MtlRegion {
	ulong x, y, z;
	ulong w, h, d;
}

<* Draws quads on a Metal device; owns its pipeline, sampler and atlas textures, which `free` releases. *>
struct Renderer {
	ObjId device;
	ObjId queue;
	ObjId pipeline;
	ulong format; // of the targets, for pipelines made later
	List{CustomPipeline} custom; // by place in the shaders `encode` gets
	ObjId sampler;
	Sheet glyphs; // coverage, one byte per pixel
	Sheet images; // RGBA
	Layer[LAYERS] layers; // the content textures of the frame's effects, in the order they come
	ulong layers_made; // content textures made so far, for tests: they are made again only when their size changes
}

<* A texture an effect's content is drawn into, as large as the effect in physical pixels. *>
struct Layer {
	ObjId texture;
	uint width, height;
}

<* The pipeline of a custom shader, made when a quad first uses it; null after it failed. *>
struct CustomPipeline {
	ObjId pipeline;
	bool tried;
}

<* An atlas texture; 2 x 2 until an atlas is drawn with. *>
struct Sheet {
	ObjId texture;
	uint width, height;
	ulong format;
	uint pixel_bytes;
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
 Create or adopt the Metal device and command queue, the pipeline for targets of `format`, the sampler and 2 x 2 atlas
 textures. When `external_device` or `external_queue` is given, it is retained and released on `free`. Returns `self`;
 when Metal refuses, logs why and fails with METAL_FAILED. Call `free` either way.
*>
fn Renderer*? Renderer.init(&self, ulong format, ObjId external_device = null, ObjId external_queue = null) {
	self.device = external_device ? external_device.retain() : mtl_create_system_default_device();
	if (!self.device) return failed("MTLCreateSystemDefaultDevice", null)~;
	self.queue = external_queue ? external_queue.retain() : self.device.send(ObjId, "newCommandQueue");
	if (!self.queue) return failed("newCommandQueue", null)~;
	self.format = format;
	self.pipeline = pipeline(self.device, format, shaders::QUAD_VERT, shaders::QUAD_FRAG)!;

	ObjId desc = objc::@class("MTLSamplerDescriptor").send(ObjId, "new");
	desc.send_void("setMinFilter:", FILTER_LINEAR);
	desc.send_void("setMagFilter:", FILTER_LINEAR);
	self.sampler = self.device.send(ObjId, "newSamplerStateWithDescriptor:", desc);
	desc.release();
	if (!self.sampler) return failed("newSamplerStateWithDescriptor", null)~;

	// the shader samples both atlases, so both need a texture before any is drawn with
	self.glyphs = { .format = MTLPixelFormat.R8_UNORM, .pixel_bytes = 1 };
	self.glyphs.replace(self.device, 2, 2, &&(char[4]) { })!;
	self.images = { .format = MTLPixelFormat.RGBA8_UNORM, .pixel_bytes = 4 };
	self.images.replace(self.device, 2, 2, &&(char[16]) { })!;
	return self;
}

<* Release what the renderer created, the device included. *>
fn void Renderer.free(&self) {
	self.glyphs.free();
	self.images.free();
	foreach (&layer : self.layers) if (layer.texture) layer.texture.release();
	if (self.sampler) self.sampler.release();
	if (self.pipeline) self.pipeline.release();
	foreach (c : self.custom) if (c.pipeline) c.pipeline.release();
	self.custom.free();
	if (self.queue) self.queue.release();
	if (self.device) self.device.release();
	*self = { };
}

<* Release the texture. *>
fn void Sheet.free(&self) {
	if (self.texture) self.texture.release();
	self.texture = null;
	self.width = self.height = 0;
}

<*
 Put `pixels` in a new texture of `width` x `height`. A new texture, not an update in place, because a command buffer
 still in flight may read the old one; it keeps the old one alive until it completes.
*>
fn void? Sheet.replace(&self, ObjId device, uint width, uint height, char* pixels) {
	ObjId desc = objc::@class("MTLTextureDescriptor")
		.send(
			ObjId,
			"texture2DDescriptorWithPixelFormat:width:height:mipmapped:",
			self.format,
			(ulong)width,
			(ulong)height,
			false
		);
	ObjId texture = device.send(ObjId, "newTextureWithDescriptor:", desc);
	if (!texture) return failed("newTextureWithDescriptor", null)~;
	texture.send_void(
		"replaceRegion:mipmapLevel:withBytes:bytesPerRow:",
		(MtlRegion) { .w = width, .h = height, .d = 1 },
		(ulong)0,
		(void*)pixels,
		(ulong)width * self.pixel_bytes
	);

	self.free();
	self.texture = texture;
	self.width = width;
	self.height = height;
}

<*
 Copy `atlas` (anything with `pixels`, `width`, `height` and `dirty`) to a new texture when its size changed or it is
 dirty, and clear `dirty`. False when Metal refused.
*>
macro bool Sheet.update(&self, ObjId device, atlas) {
	if (atlas.width == self.width && atlas.height == self.height && !atlas.dirty) return true;
	if (catch self.replace(device, atlas.width, atlas.height, atlas.pixels.ptr)) return false;
	atlas.dirty = false;
	return true;
}

<*
 Encode on `cmd` a pass that clears `target` and draws `quads`; `size` is the logical size, `scale` the pixel density.
 Glyph quads sample `glyphs` and image quads `images`, each uploaded first when it changed. Call inside an autorelease
 pool.
*>
fn void Renderer.encode(
	&self,
	ObjId cmd,
	ObjId target,
	Color clear,
	Quad[] quads,
	float[<2>] size,
	float scale,
	text::Atlas* glyphs = null,
	Images* images = null,
	ShaderSource[] shaders = { },
	ExternalTexture[] external_textures = { }
) {
	if (glyphs && !self.glyphs.update(self.device, glyphs)) {
		logging::warn("uploading the glyph atlas failed; the frame is drawn empty");
		quads = { };
	}
	if (images && !self.images.update(self.device, images)) {
		logging::warn("uploading the image atlas failed; the frame is drawn empty");
		quads = { };
	}
	// shortcut: a new buffer each frame (the command buffer keeps it alive), use a ring of buffers if it shows in profiles
	ObjId buffer;
	if (quads.len) {
		buffer = self.device.send(
			ObjId,
			"newBufferWithBytes:length:options:",
			(void*)quads.ptr,
			(ulong)quads.len * Quad::size,
			STORAGE_SHARED
		);
		if (!buffer) {
			logging::warn("no buffer for %d quads; the frame is drawn empty", quads.len);
			quads = { };
		}
	}

	// effects read their content, so it is drawn first, each into its own texture
	int layer = 0;
	for (sz i = 0; i < quads.len; i++) {
		if (!qbui::is_layer_start(&quads[i])) continue;
		sz end = qbui::layer_end(quads, i);
		if (layer < LAYERS) encode_layer(self, cmd, buffer, quads, i, end, &self.layers[layer], scale, shaders);
		layer++;
		i = end;
	}

	ObjId encoder = begin_pass(cmd, target, qbui::to_float(clear));
	if (quads.len) {
		bind(self, encoder, buffer, { { size.x, size.y }, scale, 0, { 0, 0 }, { 0, 0 } });
		layer = 0;
		for (sz start = 0; start < quads.len;) {
			if (qbui::is_layer_start(&quads[start])) {
				sz end = qbui::layer_end(quads, start);
				if (layer < LAYERS && end < quads.len && self.layers[layer].texture) {
					encoder.send_void("setFragmentTexture:atIndex:", self.layers[layer].texture, CONTENT_TEXTURE);
					draw_run(self, encoder, quads, end, end + 1, shaders);
					encoder.send_void("setFragmentTexture:atIndex:", self.images.texture, CONTENT_TEXTURE);
				} else {
					// no texture for it: the content shows without the effect
					for (sz i = start + 1; i < end;) {
						sz run_end = qbui::shader_run_end(quads, i, end);
						draw_run(self, encoder, quads, i, run_end, shaders);
						i = run_end;
					}
				}
				layer++;
				start = end + 1;
				continue;
			}
			if (qbui::is_external_texture(&quads[start])) {
				sz idx = qbui::external_texture_index(&quads[start]);
				if (idx < external_textures.len && external_textures[idx].handle) {
					encoder.send_void(
						"setFragmentTexture:atIndex:",
						(ObjId)external_textures[idx].handle,
						CONTENT_TEXTURE
					);
					draw_run(self, encoder, quads, start, start + 1, shaders);
					encoder.send_void("setFragmentTexture:atIndex:", self.images.texture, CONTENT_TEXTURE);
				}
				start++;
				continue;
			}
			sz end = qbui::shader_run_end(quads, start);
			draw_run(self, encoder, quads, start, end, shaders);
			start = end;
		}
	}
	encoder.send_void("endEncoding");
	if (buffer) buffer.release();
}

// A render pass that clears `target` to `color` and draws into it.
fn ObjId begin_pass(ObjId cmd, ObjId target, float[4] color) @private {
	ObjId pass = objc::@class("MTLRenderPassDescriptor").send(ObjId, "renderPassDescriptor");
	ObjId attachment = pass.send(ObjId, "colorAttachments").send(ObjId, "objectAtIndexedSubscript:", (ulong)0);
	attachment.send_void("setTexture:", target);
	attachment.send_void("setLoadAction:", LOAD_CLEAR);
	attachment.send_void("setStoreAction:", STORE_STORE);
	attachment.send_void("setClearColor:", (MtlClearColor) { color[0], color[1], color[2], color[3] });
	return cmd.send(ObjId, "renderCommandEncoderWithDescriptor:", pass);
}

// Bind the quads, the viewport, the atlases and a stand-in for the content texture, which only effects read.
fn void bind(Renderer* self, ObjId encoder, ObjId buffer, Viewport viewport) @private {
	encoder.send_void("setVertexBuffer:offset:atIndex:", buffer, (ulong)0, QUAD_BUFFER);
	encoder.send_void("setVertexBytes:length:atIndex:", (void*)&viewport, (ulong)Viewport::size, (ulong)0);
	encoder.send_void("setFragmentBytes:length:atIndex:", (void*)&viewport, (ulong)Viewport::size, (ulong)0);
	encoder.send_void("setFragmentTexture:atIndex:", self.glyphs.texture, (ulong)0);
	encoder.send_void("setFragmentTexture:atIndex:", self.images.texture, (ulong)1);
	encoder.send_void("setFragmentTexture:atIndex:", self.images.texture, CONTENT_TEXTURE);
	for (ulong i = 0; i <= CONTENT_TEXTURE; i++) encoder.send_void("setFragmentSamplerState:atIndex:", self.sampler, i);
}

// Draw quads [start, end), which use one shader.
fn void draw_run(Renderer* self, ObjId encoder, Quad[] quads, sz start, sz end, ShaderSource[] shaders) @private {
	ObjId run = self.pipeline_for(qbui::quad_shader(&quads[start]), shaders);
	if (!run) return;
	encoder.send_void("setRenderPipelineState:", run);
	encoder.send_void(
		"drawPrimitives:vertexStart:vertexCount:instanceCount:baseInstance:",
		PRIMITIVE_TRIANGLE_STRIP,
		(ulong)0,
		(ulong)4,
		(ulong)(end - start),
		(ulong)start
	);
}

// Draw the content of the effect whose marker is at `start` and whose quad is at `end` into `layer`, transparent
// around it; the texture is made again only when the effect's size in physical pixels changes.
fn void encode_layer(
	Renderer* self,
	ObjId cmd,
	ObjId buffer,
	Quad[] quads,
	sz start,
	sz end,
	Layer* layer,
	float scale,
	ShaderSource[] shaders
) @private {
	float[4] b = quads[start].bounds;
	uint width = (uint)math::max(1f, math::ceil(b[2] * scale));
	uint height = (uint)math::max(1f, math::ceil(b[3] * scale));
	if (!layer.texture || layer.width != width || layer.height != height) {
		ObjId desc = objc::@class("MTLTextureDescriptor")
			.send(
				ObjId,
				"texture2DDescriptorWithPixelFormat:width:height:mipmapped:",
				self.format,
				(ulong)width,
				(ulong)height,
				false
			);
		desc.send_void("setUsage:", TEXTURE_USAGE_SHADER_READ_RENDER_TARGET);
		desc.send_void("setStorageMode:", STORAGE_PRIVATE);
		ObjId texture = self.device.send(ObjId, "newTextureWithDescriptor:", desc);
		if (!texture) {
			logging::warn("no texture for an effect of %dx%d; its content is drawn without it", width, height);
			if (layer.texture) layer.texture.release();
			*layer = { }; // not the last frame's content
			return;
		}
		if (layer.texture) layer.texture.release();
		*layer = { texture, width, height };
		self.layers_made++;
	}

	ObjId encoder = begin_pass(cmd, layer.texture, { 0, 0, 0, 0 });
	if (end > start + 1) {
		// the content fills the whole texture, rounded up to pixels, as the effect reads it from 0 to 1
		bind(self, encoder, buffer, { { b[2], b[3] }, scale, 0, { b[0], b[1] }, { 0, 0 } });
		for (sz i = start + 1; i < end;) {
			sz run_end = qbui::shader_run_end(quads, i, end);
			draw_run(self, encoder, quads, i, run_end, shaders);
			i = run_end;
		}
	}
	encoder.send_void("endEncoding");
}

<*
 The pipeline for quads of custom shader `shader` (-1: qbui's own), compiled from `shaders` on first use; null, with
 a warning the first time, when it does not compile.
*>
fn ObjId Renderer.pipeline_for(&self, int shader, ShaderSource[] shaders) {
	if (shader < 0) return self.pipeline;
	if (shader >= shaders.len) return null; // core never makes such a quad
	if (!self.custom.allocator) self.custom.init(mem);
	while (self.custom.len() <= shader) self.custom.push({ });
	CustomPipeline* c = &self.custom[shader];
	if (c.tried) return c.pipeline;
	c.tried = true;
	c.pipeline = pipeline(self.device, self.format, shaders[shader].vertex, shaders[shader].fragment) ?? null;
	if (!c.pipeline) logging::warn("custom shader %d does not compile; its elements are not drawn", shader);
	return c.pipeline;
}

fn ObjId? pipeline(ObjId device, ulong format, String vertex_source, String fragment_source) @private {
	ObjId vertex = shader_function(device, vertex_source, "vertex_main")!;
	defer vertex.release();
	ObjId fragment = shader_function(device, fragment_source, "fragment_main")!;
	defer fragment.release();

	ObjId desc = objc::@class("MTLRenderPipelineDescriptor").send(ObjId, "new");
	defer desc.release();
	desc.send_void("setVertexFunction:", vertex);
	desc.send_void("setFragmentFunction:", fragment);
	ObjId target = desc.send(ObjId, "colorAttachments").send(ObjId, "objectAtIndexedSubscript:", (ulong)0);
	target.send_void("setPixelFormat:", format);
	target.send_void("setBlendingEnabled:", true);
	target.send_void("setSourceRGBBlendFactor:", BLEND_SOURCE_ALPHA);
	target.send_void("setDestinationRGBBlendFactor:", BLEND_ONE_MINUS_SOURCE_ALPHA);
	target.send_void("setSourceAlphaBlendFactor:", BLEND_ONE);
	target.send_void("setDestinationAlphaBlendFactor:", BLEND_ONE_MINUS_SOURCE_ALPHA);

	ObjId vertices = objc::@class("MTLVertexDescriptor").send(ObjId, "vertexDescriptor");
	ObjId attributes = vertices.send(ObjId, "attributes");
	for (ulong i = 0; i < Quad::size / 16; i++) {
		// one float4 per Quad field
		ObjId attribute = attributes.send(ObjId, "objectAtIndexedSubscript:", i);
		attribute.send_void("setFormat:", VERTEX_FORMAT_FLOAT4);
		attribute.send_void("setOffset:", i * 16);
		attribute.send_void("setBufferIndex:", QUAD_BUFFER);
	}
	ObjId layout = vertices.send(ObjId, "layouts").send(ObjId, "objectAtIndexedSubscript:", QUAD_BUFFER);
	layout.send_void("setStride:", (ulong)Quad::size);
	layout.send_void("setStepFunction:", STEP_PER_INSTANCE);
	desc.send_void("setVertexDescriptor:", vertices);

	ObjId error;
	ObjId pipeline = device.send(ObjId, "newRenderPipelineStateWithDescriptor:error:", desc, &error);
	if (!pipeline) return failed("newRenderPipelineStateWithDescriptor", error)~;
	return pipeline;
}

// The function `entry` of the MSL `source`, compiled when the device is set up.
fn ObjId? shader_function(ObjId device, String source, ZString entry) @private {
	void* pool = objc::pool_push();
	defer objc::pool_pop(pool);
	ObjId error;
	ObjId library = device.send(ObjId, "newLibraryWithSource:options:error:", nsstring(source), (ObjId)null, &error);
	if (!library) return failed("newLibraryWithSource", error)~;
	defer library.release();
	ObjId function = library.send(ObjId, "newFunctionWithName:", objc_string(entry));
	if (!function) return failed("newFunctionWithName", null)~;
	return function;
}

extern fn ObjId mtl_create_system_default_device() @cname("MTLCreateSystemDefaultDevice");

// Log what failed, with the NSError's description when there is one, and return the fault to raise.
fn fault failed(String what, ObjId error) @private {
	ZString reason = error ? error.send(ObjId, "localizedDescription").send(ZString, "UTF8String") : "no reason given";
	logging::error("%s failed: %s", what, reason);
	return METAL_FAILED;
}
