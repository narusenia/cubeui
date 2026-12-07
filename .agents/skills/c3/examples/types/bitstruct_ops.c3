// Bitstructs support & | ^ ~ and ==, unlike structs. `~` also sets the unused backing bits.
// expect: both true same true raw 3
import std::io;

bitstruct Mods : char { bool shift; bool ctrl; bool alt; }

fn void main()
{
	Mods a = { .shift };
	Mods b = { .ctrl };
	Mods both = a | b;
	io::printfn("both %s same %s raw %d", both.shift && both.ctrl, both == (Mods){ .shift, .ctrl }, (char)both);
}
