// `@init` runs a function before main, `@finalizer` at exit (best effort). Higher priority numbers run later.
// expect: ready 2
import std::io;

int order;

fn void first() @init(1024) => order = 1;
fn void second() @init(2000) => order = order * 2;
fn void bye() @finalizer => io::printn("bye");

fn void main()
{
	io::printfn("ready %d", order);
}
