// Wrong habit (Rust/C++/Zig): a default value on a struct field.
// Correct: const Foo FOO_DEFAULT = { .a = 3 };  then  Foo f = { ...FOO_DEFAULT, .b = 1 };
// error: Expected ';'
struct Foo { int a = 3; float b; }
fn void main() { Foo f = { .b = 1 }; }
