// `case` values may be runtime expressions (the first match wins): a switch instead of an `else if` chain on one
// value. `[^1]` indexes from the end on a List as well as a slice. Slices can be filled and copied by assignment.
// expect: drop 9 [7, 7, 0, 0]
import std::io, std::collections::list;

fn void main()
{
	int drop = 4;
	int leave = 5;
	int seen = 4;
	switch (seen)
	{
		case leave: io::print("leave ");
		case drop: io::print("drop ");
	}
	List{int} l;
	defer l.free();
	l.push(1);
	l.push(9);
	int[4] a;
	a[0..1] = 7;                 // fill
	int[2] z;
	a[2..3] = z[..];             // copy
	io::printfn("%d %s", l[^1], a);
}
