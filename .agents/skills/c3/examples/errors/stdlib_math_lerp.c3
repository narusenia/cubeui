// Wrong habit: math::lerp for scalars. It is private; use a.lerp(b, t) on vectors, or a + (b - a) * t.
// error: is '@private'
import std::math;
fn float f(float a, float b) => math::lerp(a, b, 0.5f);
