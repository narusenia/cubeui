// A method as a value: &Foo.bar is a function pointer whose first parameter is Foo*. A macro can tell it from other
// arguments with ::kind == FUNC and get Foo from params[0].type.inner, then call it through a generic thunk.
module method_handler;
import std::io;

struct Demo { bool open; }
fn void Demo.toggle(&self) => self.open = !self.open;

macro void run(target, method)
{
	$if $Typeof(method)::kind == FUNC:
		var $Self = $Typefrom($Typeof(method)::params[0].type.inner);
		$assert $Self::typeid == $Typeof(*target)::typeid : "the method belongs to another type";
		method(target);
	$else
		io::printn("not a method");
	$endif
}

fn void main()
{
	Demo d;
	run(&d, &Demo.toggle);
	run(&d, 1);
	io::printfn("%s", d.open);
}
// expect: not a method
// expect: true
