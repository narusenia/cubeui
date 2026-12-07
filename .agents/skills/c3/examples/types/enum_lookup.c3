// Find an enum value by an associated value with Enum::lookup_field (an optional), not a loop over values.
// expect: found NOT_FOUND
import std::io;

enum Status : (int code)
{
	OK { 200 },
	NOT_FOUND { 404 },
}

fn void main()
{
	Status? s = Status::lookup_field(code, 404);
	if (try s) io::printfn("found %s", s);
}
