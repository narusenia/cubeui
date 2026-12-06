// The prelude of a custom shader element: include it, then define `custom`, which colors one pixel of the element.
// qbui rounds the element's corners and cuts it to its clip around what `custom` returns.
//
//     #include "qbui.slang"
//     float4 custom(ShaderInput input) { return float4(input.uv, 0, 1); }

#include "common.slang"

struct ShaderInput
{
    float2 uv;        // 0 to 1 across the element, from its top-left corner
    float2 position;  // logical pixels from the element's top-left corner
    float2 size;      // the element's size in logical pixels
    float time;       // seconds of App time when the element rendered
    float scale;      // physical pixels per logical pixel
    float4 a;         // the element's two parameters
    float4 b;
};

// Straight alpha, as everywhere in qbui.
float4 custom(ShaderInput input);

// For a shader element with children (`cx.@shader`): the color its children drew at `uv`, 0 to 1 across the element,
// in straight alpha. They are drawn first into a texture of the element's size; elsewhere it reads nothing.
float4 content(float2 uv)
{
    float4 c = content_texture.Sample(content_sampler, uv);
    return c.a > 0 ? float4(c.rgb / c.a, c.a) : float4(0, 0, 0, 0);
}

float4 shade(Varyings v)
{
    ShaderInput input;
    input.size = v.half_size * 2;
    input.position = v.local + v.half_size;
    input.uv = input.position / max(input.size, 1e-6);
    input.time = v.uv.x;
    input.scale = viewport.scale;
    input.a = v.background;
    input.b = v.border_color;

    float4 color = custom(input);
    float radius = min(v.params.x, min(v.half_size.x, v.half_size.y));
    // v.uv.y: the opacity of the element and its fading ancestors
    color.a *= v.uv.y * saturate(0.5 - rounded_box(v.local, v.half_size, radius) * viewport.scale);
    return color;
}
