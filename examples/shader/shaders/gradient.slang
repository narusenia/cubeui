// A diagonal gradient between the element's two colors, swaying with time.

#include "cubeui.slang"

float4 custom(ShaderInput input)
{
    float wave = 0.5 + 0.5 * sin(input.time * 2 + (input.uv.x + input.uv.y) * 3.14159);
    return lerp(input.a, input.b, wave);
}
