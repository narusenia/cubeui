// Vector math: ordering with comp_*, lerp and clamp on float vectors, element-wise min/max, conversions.
// expect: lt [<true, false>]
// expect: mix [<128, 50, 150, 255>]
// expect: len 5.00
import std::io, std::math;

fn void main()
{
	int[<2>] iv = { 1, 5 };
	int[<2>] jv = { 2, 3 };
	io::printfn("lt %s", iv.comp_lt(jv));            // `iv < jv` is an error; `==` gives one bool
	char[<4>] a = { 0, 0, 100, 255 };
	char[<4>] b = { 255, 100, 200, 255 };
	float[<4>] m = ((float[<4>])a).lerp((float[<4>])b, 0.5);
	m = math::clamp(m + 0.5, (float[<4>])0, (float[<4>])255);   // bounds must be vectors too
	io::printfn("mix %s", (int[<4>])m);
	float[<2>] p = { 3, 4 };
	io::printfn("len %.2f", p.length());
}
