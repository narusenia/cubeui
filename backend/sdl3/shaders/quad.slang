// Rounded rectangles with borders and soft shadows, and glyphs from the atlas, one instance per quad,
// drawn as a 4-vertex strip.

struct Viewport
{
    float2 size;  // logical pixels
    float scale;  // physical pixels per logical pixel
    float unused;
};
ConstantBuffer<Viewport> viewport;
Texture2D<float> atlas;               // glyph coverage
SamplerState atlas_sampler;
Texture2D<float4> images;             // RGBA, straight alpha
SamplerState image_sampler;

struct Quad
{
    float4 bounds : BOUNDS;           // x, y, width, height in logical pixels
    float4 background : BACKGROUND;   // straight alpha
    float4 border_color : BORDER_COLOR;
    float4 params : PARAMS;           // corner radius, border width, shadow blur (0 = not a shadow), 1 = glyph, 2 = image
    float4 uv : UV;                   // glyphs and images: x, y, width, height in their atlas, in pixels
    float4 clip : CLIP;               // x, y, width, height in logical pixels; width 0 = no clip
    float4 clip_radius : CLIP_RADIUS; // corner radii of the clip: top-left, top-right, bottom-right, bottom-left
};

struct Varyings
{
    float4 position : SV_Position;
    float2 local : LOCAL;             // position relative to the center, logical pixels
    float2 uv : UV;                   // atlas pixels
    float2 pixel : PIXEL;             // logical pixels from the window's top-left
    nointerpolation float4 clip : CLIP;
    nointerpolation float4 clip_radius : CLIP_RADIUS;
    nointerpolation float2 half_size : HALF_SIZE;
    nointerpolation float4 background : BACKGROUND;
    nointerpolation float4 border_color : BORDER_COLOR;
    nointerpolation float4 params : PARAMS;
};

[shader("vertex")]
Varyings vertex_main(Quad quad, uint vertex_id : SV_VertexID)
{
    float2 corner = float2(vertex_id & 1, vertex_id >> 1);
    float blur = quad.params.z;
    float2 origin = quad.bounds.xy - blur;           // shadows reach `blur` beyond their rectangle
    float2 size = quad.bounds.zw + 2 * blur;
    float2 pixel = origin + corner * size;
    float2 clip = pixel / viewport.size * 2 - 1;

    Varyings out;
    out.position = float4(clip.x, -clip.y, 0, 1);
    out.local = pixel - (quad.bounds.xy + quad.bounds.zw / 2);
    out.half_size = quad.bounds.zw / 2;
    out.background = quad.background;
    out.border_color = quad.border_color;
    out.params = quad.params;
    out.uv = quad.uv.xy + corner * quad.uv.zw;
    out.pixel = pixel;
    out.clip = quad.clip;
    out.clip_radius = quad.clip_radius;
    return out;
}

float rounded_box(float2 p, float2 half_size, float radius)
{
    float2 q = abs(p) - half_size + radius;
    return length(max(q, 0)) + min(max(q.x, q.y), 0) - radius;
}

[shader("fragment")]
float4 fragment_main(Varyings v) : SV_Target
{
    if (v.clip.z > 0 && (any(v.pixel < v.clip.xy) || any(v.pixel >= v.clip.xy + v.clip.zw)))
    {
        discard;
    }

    float4 color = shade(v);
    if (any(v.clip_radius > 0))
    {
        // the radius of the corner in this pixel's quarter of the clip
        float2 half_clip = v.clip.zw / 2;
        float2 p = v.pixel - (v.clip.xy + half_clip);
        float radius = p.x < 0 ? (p.y < 0 ? v.clip_radius.x : v.clip_radius.w)
                               : (p.y < 0 ? v.clip_radius.y : v.clip_radius.z);
        radius = min(radius, min(half_clip.x, half_clip.y));
        color.a *= saturate(0.5 - rounded_box(p, half_clip, radius) * viewport.scale);
    }
    return color;
}

float4 shade(Varyings v)
{
    if (v.params.w == 1)
    {
        float2 size;
        atlas.GetDimensions(size.x, size.y);
        return float4(v.background.rgb, v.background.a * atlas.Sample(atlas_sampler, v.uv / size));
    }

    float radius = min(v.params.x, min(v.half_size.x, v.half_size.y));
    float border = v.params.y;
    float blur = v.params.z;
    float d = rounded_box(v.local, v.half_size, radius);

    if (v.params.w == 2)
    {
        float2 size;
        images.GetDimensions(size.x, size.y);
        float4 texel = images.Sample(image_sampler, v.uv / size);
        return float4(texel.rgb, texel.a * v.background.a * saturate(0.5 - d * viewport.scale));
    }

    if (blur > 0)
    {
        float shadow = 1 - smoothstep(-blur, blur, d);
        return float4(v.background.rgb, v.background.a * shadow);
    }

    float coverage = saturate(0.5 - d * viewport.scale);
    float4 color = v.background;
    if (border > 0)
    {
        float inside_border = saturate(0.5 - (d + border) * viewport.scale);
        color = lerp(v.border_color, v.background, inside_border);
    }
    return float4(color.rgb, color.a * coverage);
}
