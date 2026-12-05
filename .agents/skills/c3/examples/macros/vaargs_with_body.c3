// A macro with a typed parameter, raw vaargs and a trailing body; the vaargs are told apart by type at compile time.
module vaargs_with_body;
import std::io;

struct Style {
	int w;
}

struct OnClick {
	int id;
}

macro OnClick on_click(int id) => { id };

macro void @div(Style style = { }, ...; @body()) {
	io::printfn("style %d", style.w);
	$for var $i = 0; $i < $vaarg.len; $i++:
		$if $Typeof($vaarg[$i])::typeid == OnClick::typeid:
			io::printfn("click %d", $vaarg[$i].id);
		$else
			$error "only handlers after the style";
		$endif
	$endfor
	@body();
}

fn void main() {
	@div({ .w = 3 }, on_click(7), on_click(8)) { io::printn("body"); }; // an untyped literal still binds to Style
	@div({ .w = 4 }) { io::printn("no handlers"); };
	@div() { io::printn("defaults"); };
}
