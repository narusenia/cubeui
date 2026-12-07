// A function or macro that forwards a format string is only checked when it carries `@format(index)`.
// The index counts from 0 and includes `self` in a method macro.
// expect: 3 left
import std::io;

struct Label { int unused; }

macro void Label.printf(&self, String format, ...) @format(1)
{
	@pool() { io::printn(string::tformat(format, ...$vaarg)); };
}

fn void main()
{
	Label l;
	l.printf("%d left", 3);
}
