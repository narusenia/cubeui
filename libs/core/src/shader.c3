// Elements filled by the application's own fragment shaders, written in Slang on top of tools/shaders/qbui.slang.
module qbui;
import std::collections::list;

<*
 A custom shader as the backends take it, generated from Slang by `mise run shaders` (or the same slangc commands):
 the vertex and fragment stages in MSL for Metal, and in SPIR-V for Vulkan.
*>
struct ShaderSource {
	String vertex;
	String fragment;
	char[] vertex_spirv;
	char[] fragment_spirv;
}

<* A shader the App knows, from `app.shader`; elements fill with it through `cx.shader`. *>
struct Shader {
	uint id; // place in the App's shaders, plus one; 0 = none
}

<* What a shader element draws with: its shader, the App time when it rendered and its two parameters. *>
struct ShaderFill @private {
	Shader shader;
	float time; // seconds
	float[4] a, b;
	bool effect; // the shader reads the children, drawn first into a texture: `cx.@shader`
}

<* Add `source` to the shaders the App draws with; the backends compile it when an element first uses it. *>
fn Shader App.shader(&self, ShaderSource source) {
	if (!self.shaders.allocator) self.shaders.init(self.allocator);
	self.shaders.push(source);
	return { (uint)self.shaders.len() };
}

<*
 An element colored by `shader`, which gets `a` and `b` as its parameters: `cx.shader(gradient, { .w = 200, .h = 80 },
 a: { 1, 0, 0, 1 })`. With `animated`, the entity renders again every frame, so the shader sees the time move.
*>
macro void Cx.shader(
	&self,
	Shader shader,
	Style style = { },
	float[4] a = { },
	float[4] b = { },
	bool animated = false,
	...
) {
	self.open(style, $$FILE, $$LINE);
	attach_all(self, ...$vaarg);
	ShaderFill fill = { shader, (float)self.app.time.to_sec(), a, b, false };
	self.parent.shader = alloc::new(self.elements, ShaderFill, fill);
	self.close();
	if (animated) self.notify();
}

<*
 An effect over the children: they are drawn first into a texture as large as the element, and `effect` colors the
 element from it, reading it with `content(uv)` (see tools/shaders/qbui.slang), like a CSS filter. Layout and clicks
 stay
 with the children; only how they look changes. `cx.@shader(frost, { .p = 12 }, a: { 1, 1, 1, 0.3 }) { ... };`
*>
macro void Cx.@shader(
	&self,
	Shader effect,
	Style style = { },
	float[4] a = { },
	float[4] b = { },
	bool animated = false; @body()
) {
	self.open(style, $$FILE, $$LINE);
	defer if (animated) self.notify();
	defer self.close(); // also when the body returns
	ShaderFill fill = { effect, (float)self.app.time.to_sec(), a, b, true };
	self.parent.shader = alloc::new(self.elements, ShaderFill, fill);
	@body();
}

<* The quad of a shader element: kind 5, the shader's place in params.y, the time in uv.x and the opacity in uv.y. *>
fn void push_shader(Element* e, List{Quad}* out, Clip clip) @private {
	ShaderFill* fill = e.shader;
	if (!fill.shader.id) return; // a Shader the App never made
	push_clipped(
		out,
		{
			.bounds = { e.rect.x, e.rect.y, e.rect.w, e.rect.h },
			.background = fill.a,
			.border_color = fill.b,
			.params = { e.style.rounded, (float)(fill.shader.id - 1), 0, 5 },
			.uv = { fill.time, 1, 0, 0 },
		},
		clip
	);
}

<*
 The marker before an effect's content: its bounds are the element's, which the content texture covers. Never cut,
 so the effect quad that ends the content always has its start.
*>
fn void push_layer_start(Element* e, List{Quad}* out) @private {
	out.push({ .bounds = { e.rect.x, e.rect.y, e.rect.w, e.rect.h }, .params = { 0, 0, 0, 6 } });
}

<* The effect quad that ends an effect's content: a shader element's quad marked in uv.z, kept even when cut away. *>
fn void push_layer_end(Element* e, List{Quad}* out, Clip clip) @private {
	ShaderFill* fill = e.shader;
	Quad q = {
		.bounds = { e.rect.x, e.rect.y, e.rect.w, e.rect.h },
		.background = fill.a,
		.border_color = fill.b,
		.params = { e.style.rounded, (float)(fill.shader.id - 1), 0, 5 },
		.uv = { fill.time, 1 - clip.fade, 1, 0 },
	};
	if (clip.rect[2] > 0) {
		q.clip = clip.rect;
		q.clip_radius = clip.radius;
	}
	out.push(q);
}

<* The place in `Surface.draw`'s shaders of the custom shader `quad` uses; -1 for qbui's own shader. *>
fn int quad_shader(Quad* quad) => quad.params[3] == 5 ? (int)quad.params[1] : -1;

<*
 The end of the run of quads from `start` that use the same shader, so a backend draws each run in one call; it stops
 at `limit` (the end of `quads` when 0) and before the start of an effect's content.
*>
fn sz shader_run_end(Quad[] quads, sz start, sz limit = 0) {
	if (!limit) limit = quads.len;
	if (is_external_texture(&quads[start])) return start + 1;
	int shader = quad_shader(&quads[start]);
	sz end = start + 1;
	while (end < limit && quad_shader(
		&quads[end]
	) == shader && !is_layer_start(&quads[end]) && !is_external_texture(&quads[end])) end++;
	return end;
}

<*
 Whether `quad` starts the content of an effect (`cx.@shader`): the quads after it, up to `layer_end`, are drawn into
 a texture of its bounds' size at the display's scale, which the effect quad at `layer_end` reads as `content_texture`.
 A backend draws neither this marker nor the content in the main pass. Effects do not nest.
*>
fn bool is_layer_start(Quad* quad) => quad.params[3] == 6;

<* Whether `quad` is the effect quad that ends the content of an effect. *>
fn bool is_layer_end(Quad* quad) => quad.params[3] == 5 && quad.uv[2] == 1;

<*
 The place of the effect quad that ends the content starting at `start`.
 @require is_layer_start(&quads[start])
*>
fn sz layer_end(Quad[] quads, sz start) {
	sz end = start + 1;
	while (end < quads.len && !is_layer_end(&quads[end])) end++;
	return end;
}
