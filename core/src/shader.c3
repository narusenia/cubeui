// Elements filled by the application's own fragment shaders, written in Slang on top of shaders/cubeui.slang.
module cubeui;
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
struct ShaderFill {
	Shader shader;
	float time; // seconds
	float[4] a, b;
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
	ShaderFill fill = { shader, (float)((double)self.app.time / 1_000_000), a, b };
	self.parent.shader = alloc::new(self.elements, ShaderFill, fill);
	self.close();
	if (animated) self.notify();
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

<* The place in `Surface.draw`'s shaders of the custom shader `quad` uses; -1 for cubeui's own shader. *>
fn int quad_shader(Quad* quad) => quad.params[3] == 5 ? (int)quad.params[1] : -1;

<* The end of the run of quads from `start` that use the same shader, so a backend draws each run in one call. *>
fn sz shader_run_end(Quad[] quads, sz start) {
	int shader = quad_shader(&quads[start]);
	sz end = start + 1;
	while (end < quads.len && quad_shader(&quads[end]) == shader) end++;
	return end;
}
