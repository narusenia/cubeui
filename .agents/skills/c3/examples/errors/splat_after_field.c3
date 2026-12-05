// Wrong habit (JS/Rust order): the splat after the fields it should not override, { .a = 1, ...BASE }.
// Correct: the splat comes first in a named initializer: { ...BASE, .a = 1 }
// error: You’re using both named and unnamed values in the same initializer.
struct Foo { int a; int b; }
const Foo BASE = { .a = 3, .b = 4 };
fn void main() { Foo f = { .a = 1, ...BASE }; }
