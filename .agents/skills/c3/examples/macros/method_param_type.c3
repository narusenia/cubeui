// The type of a method's parameter, by reflection: params counts self, and .type is a typeid.
module method_param_type;
import std::io;

enum Msg { INC, DEC }
struct Counter { int n; }
fn void Counter.update(&self, int unused, Msg msg) => self.n += msg == INC ? 1 : -1;

macro message_type($Type) => $Typefrom($Typeof(&$Type.update)::params[2].type)::typeid;

fn void main()
{
	io::printfn("%s", message_type(Counter) == Msg::typeid);
	$if $defined(Counter.update):
		io::printn("has update");
	$endif
}
// expect: true
// expect: has update
