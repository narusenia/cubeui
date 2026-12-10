// One module name can have a plain section and a generic one: `bar::plain()` and `bar::Box{int}` both work,
// which lets a library offer its generic types under its main module name.
// expect: 4 1
module bar;
fn int plain() => 1;

module bar <Type>;
struct Box { Type value; }

module main;
import bar, std::io;

fn void main() {
	bar::Box{int} b = { 4 };
	io::printfn("%d %d", b.value, bar::plain());
}
