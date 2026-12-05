// $$LINE (and $$FILE) in a macro is the line of the outermost call: two calls inside another macro both see the
// line where that macro was called. Code that keys state by call site must tell such calls apart another way.
module line_in_nested_macros;
import std::io;

macro int where() => $$LINE;

macro int[2] both()
{
	int a = where();
	int b = where();
	return { a, b };
}

fn void main()
{
	int[2] w = both();
	io::printfn("%s", w[0] == w[1]);
}
// expect: true
