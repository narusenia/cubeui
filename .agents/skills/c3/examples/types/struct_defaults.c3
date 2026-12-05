// Rust's Default in C3: no field defaults and no static methods, so keep the defaults in a module constant
// and splat it first into a named initializer; later fields override it, a given 0 included.
module struct_defaults;
import std::io;

struct Pos { int x; int y; }
struct Spring { float stiffness; float damping; float target; Pos at; }

const Spring SPRING_DEFAULT = { .stiffness = 170, .damping = 26, .at = { 1, 2 } };

fn Spring stiff() => { ...SPRING_DEFAULT, .stiffness = 400 };

fn void main()
{
	Spring a = { ...SPRING_DEFAULT, .target = 1 };
	Spring b = { ...SPRING_DEFAULT, .damping = 0 };  // an explicit 0 overrides
	Spring c = { ...stiff(), .at.x = 9 };            // any value splats; .at.x keeps at.y
	Spring d = { ...SPRING_DEFAULT, .at = { .x = 9 } }; // .at = {...} replaces all of at
	io::printfn("%.0f %.0f %.0f", a.stiffness, a.damping, a.target);
	io::printfn("%.0f", b.damping);
	io::printfn("%.0f %d %d", c.stiffness, c.at.x, c.at.y);
	io::printfn("%d %d", d.at.x, d.at.y);
}
// expect: 170 26 1
// expect: 0
// expect: 400 9 2
// expect: 9 0
