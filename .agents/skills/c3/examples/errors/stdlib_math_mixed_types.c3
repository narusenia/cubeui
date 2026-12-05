// `math::min` / `math::max` need both arguments of one type; a bare `0` is an int next to a float.
// error: The input types must be equal
import std::math;
fn float clamp_width(float w) => math::max(w, 0);
