// `%s` on a struct prints only its type and address; give the type `to_format`, or list its fields at compile time.
module format_structs;
import std::io;

struct Id {
	uint index;
}

fn sz? Id.to_format(&self, Formatter* f) @dynamic => f.printf("#%d", self.index); // sz?, not usz?

struct Spot {
	float x, y;
}

struct Item {
	String name;
	Id id;
	Spot at;
}

fn void main() {
	Item item = { "apples", { 3 }, { 1, 2 } };
	io::printfn("%s", item.at); // <struct type:..., addr:...>
	io::printfn("%s", item.id); // #3
	DString out;
	out.tinit();
	$foreach $m : Item::members:
		out.appendf("%s=%s ", $m.name, item.$m); // item.$m, not the deprecated $m.get(&item)
	$endforeach
	io::printn(out.str_view());
	// a DString's view points into the builder: copy it to keep it, never free the view
	String kept = out.str_view().copy(mem);
	defer kept.free(mem);
}
// expect: #3
// expect: name=apples id=#3 at=<struct
