// `@tag(name, value)` on struct members, read at compile time while walking the members.
// A `$foreach` body is not a scope: wrap locals in `{ }`, or the second pass redeclares them.
// expect: width 10 px
// expect: weight 2 none
import std::io;

struct Style
{
	float width @tag("unit", "px");
	float weight;
}

fn void main()
{
	Style s = { .width = 10, .weight = 2 };
	$foreach $m : Style::members:
	{
		String unit = "none";
		$if $m.has_tag("unit"):
			unit = $m.get_tag("unit");
		$endif
		io::printfn("%s %.0f %s", $m.name, s.$m, unit);
	}
	$endforeach
}
