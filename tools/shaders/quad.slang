// Rounded rectangles with borders and soft shadows, glyphs and images from their atlases, triangles and round-ended
// line segments.

#include "common.slang"

// Whether `p`, from the box's top-left corner, falls in a gap between dashes `dash` long, measured along the nearest
// edge: across the box on the top and bottom, down it on the left and right.
bool dash_gap(float2 p, float2 half_size, float dash)
{
    float across = min(p.y, 2 * half_size.y - p.y);
    float down = min(p.x, 2 * half_size.x - p.x);
    float along = across < down ? p.x : p.y;
    return fmod(along, 2 * dash) >= dash;
}

float4 shade(Varyings v)
{
    if (v.params.w == 3)
    {
        return v.background;
    }
    if (v.params.w == 4)
    {
        // coverage from the distance to the segment, so the ends come out round
        float2 pa = v.pixel - v.segment.xy;
        float2 ba = v.segment.zw - v.segment.xy;
        float h = saturate(dot(pa, ba) / max(dot(ba, ba), 1e-6));
        float d = length(pa - ba * h);
        // the soft edge of a fill: only the side away from the fill, which covers the other
        if (v.half_size.y != 0 && (ba.x * pa.y - ba.y * pa.x) * v.half_size.y < 0)
        {
            return float4(0, 0, 0, 0);
        }
        return float4(v.background.rgb, v.background.a * saturate((v.half_size.x - d) * viewport.scale + 0.5));
    }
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
        // premultiplied in the atlas, so linear sampling at an image's edge does not darken it
        float4 texel = images.Sample(image_sampler, v.uv / size);
        float3 rgb = texel.a > 0 ? texel.rgb / texel.a : float3(0, 0, 0);
        return float4(rgb, texel.a * v.background.a * saturate(0.5 - d * viewport.scale));
    }

    if (v.params.w == 7)
    {
        float4 texel = content_texture.Sample(content_sampler, v.uv);
        return float4(texel.rgb, texel.a * v.background.a * saturate(0.5 - d * viewport.scale));
    }

    if (blur > 0)
    {
        float shadow = 1 - smoothstep(-blur, blur, d);
        return float4(v.background.rgb, v.background.a * shadow);
    }

    float coverage = saturate(0.5 - d * viewport.scale);
    float4 color = v.gradient.x > 0 ? gradient_color(v) : v.background;
    if (v.gradient.w > 0 && dash_gap(v.local + v.half_size, v.half_size, v.gradient.w))
    {
        // a gap between dashes: no border here
    }
    else if (any(v.sides > 0))
    {
        // the room inside borders of their own width on each side, its corners rounded by what the widest leaves
        float4 s = v.sides; // top, right, bottom, left
        float2 offset = float2(s.w - s.y, s.x - s.z) / 2;
        float2 inner = max(v.half_size - float2(s.w + s.y, s.x + s.z) / 2, float2(0, 0));
        float inner_radius = max(radius - max(max(s.x, s.y), max(s.z, s.w)), 0);
        float inside_border = saturate(0.5 - rounded_box(v.local - offset, inner, inner_radius) * viewport.scale);
        if (color.a == 0) color.rgb = v.border_color.rgb; // no background: its edge must not darken toward black
        color = lerp(v.border_color, color, inside_border);
    }
    else if (border > 0)
    {
        float inside_border = saturate(0.5 - (d + border) * viewport.scale);
        if (color.a == 0) color.rgb = v.border_color.rgb;
        color = lerp(v.border_color, color, inside_border);
    }
    return float4(color.rgb, color.a * coverage);
}
