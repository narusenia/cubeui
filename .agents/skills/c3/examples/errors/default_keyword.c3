// Wrong habit (Rust): Default::default() / a method named default. `default` is a keyword (switch).
// Correct: a constant such as FOO_DEFAULT, splatted: { ...FOO_DEFAULT, .a = 1 }
// error: This is a reserved keyword and can't be used as a function name.
struct Foo { int a; }
fn Foo default() => { .a = 3 };
fn void main() { Foo f = default(); }
