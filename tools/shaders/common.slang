// What every qbui fragment shader shares: the quad each instance is, the vertex shader that places it as a 4-vertex
// strip, and the fragment shader that cuts `shade`'s color to the clip. A shader defines `shade` after including this.

struct Viewport
{
    float2 size;  // logical pixels
    float scale;  // physical pixels per logical pixel
    float unused;
    float2 origin;  // logical pixels of the window at the target's top-left: an effect's corner when drawing its content
    float2 unused2;
};
ConstantBuffer<Viewport> viewport;
Texture2D<float> atlas;               // glyph coverage
SamplerState atlas_sampler;
Texture2D<float4> images;             // RGBA, premultiplied alpha
SamplerState image_sampler;
Texture2D<float4> content_texture;    // an effect's children, premultiplied; see `content` in qbui.slang
SamplerState content_sampler;

struct Quad
{
    float4 bounds : BOUNDS;           // x, y, width, height in logical pixels
    float4 background : BACKGROUND;   // straight alpha
    float4 border_color : BORDER_COLOR;
    // corner radius, border width, shadow blur (0 = not a shadow), kind: 1 = glyph, 2 = image, 3 = triangle, 4 = segment
    float4 params : PARAMS;
    // glyphs and images: x, y, width, height in their atlas, in pixels
    // triangles: bounds holds the first two points and uv.xy the third
    // segments: bounds holds the ends, uv.x half the width, uv.y 1 or -1 to draw only left or right of a fill's edge
    float4 uv : UV;
    float4 clip : CLIP;               // x, y, width, height in logical pixels; width 0 = no clip
    float4 clip_radius : CLIP_RADIUS; // corner radii of the clip: top-left, top-right, bottom-right, bottom-left
    float4 gradient : GRADIENT;       // kind (0 = none, 1 = linear, 2 = radial), angle in radians, number of stops, dash
    float4 stop_rgb : STOP_RGB;       // each stop's color as r + g * 256 + b * 65536: stops 0 to 3
    float4 stop_rgb_more : STOP_RGB_MORE; // stops 4 to 7
    float4 stop_alpha : STOP_ALPHA;   // 0..1
    float4 stop_alpha_more : STOP_ALPHA_MORE;
    float4 stop_at : STOP_AT;         // where each stop is, 0..1
    float4 stop_at_more : STOP_AT_MORE;
    float4 sides : SIDES;             // boxes: border widths of the top, right, bottom and left; all 0 = params.y on each
    float4 transform : TRANSFORM;     // p -> [m -n; n m] p + (x, y), as m, n, x, y; all 0 = none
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
    nointerpolation float4 segment : SEGMENT;   // segments: the two ends
    nointerpolation float4 gradient : GRADIENT;
    nointerpolation float4 stop_rgb : STOP_RGB;
    nointerpolation float4 stop_rgb_more : STOP_RGB_MORE;
    nointerpolation float4 stop_alpha : STOP_ALPHA;
    nointerpolation float4 stop_alpha_more : STOP_ALPHA_MORE;
    nointerpolation float4 stop_at : STOP_AT;
    nointerpolation float4 stop_at_more : STOP_AT_MORE;
    nointerpolation float4 sides : SIDES;
};

[shader("vertex")]
Varyings vertex_main(Quad quad, uint vertex_id : SV_VertexID)
{
    float2 corner = float2(vertex_id & 1, vertex_id >> 1);
    float blur = quad.params.z;
    float2 origin = quad.bounds.xy - blur;           // shadows reach `blur` beyond their rectangle
    float2 size = quad.bounds.zw + 2 * blur;
    float2 pixel = origin + corner * size;
    float2 half_size = quad.bounds.zw / 2;
    if (quad.params.w == 3)
    {
        // the fourth vertex repeats the third, so the strip's second triangle is empty
        pixel = vertex_id == 0 ? quad.bounds.xy : (vertex_id == 1 ? quad.bounds.zw : quad.uv.xy);
    }
    else if (quad.params.w == 4)
    {
        // a box around the segment, one physical pixel wider than the stroke on every side for its soft edge
        float2 a = quad.bounds.xy;
        float2 b = quad.bounds.zw;
        float len = length(b - a);
        float2 d = len > 0 ? (b - a) / len : float2(1, 0);
        float2 n = float2(-d.y, d.x);
        float reach = quad.uv.x + 1 / viewport.scale;
        pixel = (corner.x == 0 ? a - d * reach : b + d * reach) + n * reach * (corner.y * 2 - 1);
        half_size = quad.uv.xy;
    }
    // turned and scaled where it shows; `pixel`, which clips and shades it, stays where layout put it
    float2 shown = pixel;
    if (any(quad.transform != 0))
    {
        float m = quad.transform.x;
        float n = quad.transform.y;
        shown = float2(m * pixel.x - n * pixel.y, n * pixel.x + m * pixel.y) + quad.transform.zw;
    }
    float2 clip = (shown - viewport.origin) / viewport.size * 2 - 1;

    Varyings out;
    out.position = float4(clip.x, -clip.y, 0, 1);
    out.local = pixel - (quad.bounds.xy + quad.bounds.zw / 2);
    out.half_size = half_size;
    out.segment = quad.bounds;
    out.background = quad.background;
    out.border_color = quad.border_color;
    out.params = quad.params;
    out.uv = quad.uv.xy + corner * quad.uv.zw;
    out.pixel = pixel;
    out.clip = quad.clip;
    out.clip_radius = quad.clip_radius;
    out.gradient = quad.gradient;
    out.stop_rgb = quad.stop_rgb;
    out.stop_rgb_more = quad.stop_rgb_more;
    out.stop_alpha = quad.stop_alpha;
    out.stop_alpha_more = quad.stop_alpha_more;
    out.stop_at = quad.stop_at;
    out.stop_at_more = quad.stop_at_more;
    out.sides = quad.sides;
    return out;
}

float4 stop_color(Varyings v, int i)
{
    uint rgb = (uint)(i < 4 ? v.stop_rgb[i] : v.stop_rgb_more[i - 4]);
    float alpha = i < 4 ? v.stop_alpha[i] : v.stop_alpha_more[i - 4];
    return float4(float(rgb & 255) / 255, float((rgb >> 8) & 255) / 255, float((rgb >> 16) & 255) / 255, alpha);
}

// The color of a gradient at this pixel: linear along its angle, as CSS measures the line, or radial to the sides.
float4 gradient_color(Varyings v)
{
    float t;
    if (v.gradient.x == 1)
    {
        float a = v.gradient.y;
        float2 d = float2(sin(a), -cos(a));
        float length_ = abs(2 * v.half_size.x * d.x) + abs(2 * v.half_size.y * d.y);
        t = dot(v.local, d) / max(length_, 1e-6) + 0.5;
    }
    else
    {
        t = length(v.local / max(v.half_size, float2(1e-6, 1e-6)));
    }
    t = saturate(t);
    int count = (int)v.gradient.z;
    float4 color = stop_color(v, 0);
    float at = v.stop_at.x;
    if (t <= at)
    {
        return color;
    }
    for (int i = 1; i < 8; i++)
    {
        if (i >= count)
        {
            break;
        }
        float4 next = stop_color(v, i);
        float next_at = i < 4 ? v.stop_at[i] : v.stop_at_more[i - 4];
        if (t <= next_at)
        {
            // premultiplied, so a stop fading to transparent does not pull its neighbour's color toward black
            float4 mixed = lerp(float4(color.rgb * color.a, color.a), float4(next.rgb * next.a, next.a), (t - at) / max(next_at - at, 1e-6));
            return mixed.a > 0 ? float4(mixed.rgb / mixed.a, mixed.a) : float4(0, 0, 0, 0);
        }
        color = next;
        at = next_at;
    }
    return color;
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
