// expect: 5.000000 [<1.000000, 2.000000>]
// A generic function that does something different per type parameter: `$switch Type:` with `$case <type>:`.
module mix <Type>;
fn float[<4>] to_vector(Type v) {
	$switch Type:
		$case float: return { v, 0, 0, 0 };
		$case float[<2>]: return { v.x, v.y, 0, 0 };
	$endswitch
}
fn Type from_vector(float[<4>] v) {
	$switch Type:
		$case float: return v.x;
		$case float[<2>]: return v.xy;
	$endswitch
}
fn Type halfway(Type a, Type b) => from_vector((to_vector(a) + to_vector(b)) / 2);

module type_switch;
import mix, std::io;

fn void main()
{
	io::printfn("%s %s", mix::halfway{float}(0, 10), mix::halfway{float[<2>]}({ 0, 0 }, { 2, 4 }));
}
