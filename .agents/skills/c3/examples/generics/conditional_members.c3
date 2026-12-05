// expect: woof
// A generic function that needs more of `Type` than every instance has: gate it with @if($defined(...)).
// Box{int} has no speak; Box{Dog} has one. Without the @if, Box{int} fails to compile.
module box <Type>;
import std::io;
struct Box { Type v; }
fn void Box.speak(&self) @if($defined(Type.speak)) => self.v.speak();

module conditional_members;
import box, std::io;
struct Dog { int a; }
fn void Dog.speak(&self) => io::printn("woof");

fn void main()
{
	Box{int} plain;
	Box{Dog} dog;
	dog.speak();
	io::printfn("int box has speak: %s", $defined(plain.speak));
}
