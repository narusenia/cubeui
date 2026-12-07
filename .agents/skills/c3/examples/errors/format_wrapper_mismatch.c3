// With `@format`, a wrapper's format string is checked like io::printf; without it, the mismatch compiles.
// error: Expected a number here, but it was a value of type 'String'.
import std::io;
macro void show(String format, ...) @format(0) { @pool() { io::printn(string::tformat(format, ...$vaarg)); }; }
fn void f() { show("%d", "x"); }
