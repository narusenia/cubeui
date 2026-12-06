// An effect over the children of a shader element: a small box blur of what they drew, tinted toward `a` by a.w.

#include "qbui.slang"

float4 custom(ShaderInput input)
{
    float2 step = 0.5 / max(input.size, 1);
    float4 sum = 0;
    for (int y = -2; y <= 2; y++)
    {
        for (int x = -2; x <= 2; x++)
        {
            float4 c = content(input.uv + float2(x, y) * step);
            sum += float4(c.rgb * c.a, c.a);
        }
    }
    sum /= 25;
    float3 color = sum.a > 0 ? sum.rgb / sum.a : float3(0, 0, 0);
    return float4(lerp(color, input.a.rgb, input.a.w), sum.a);
}
