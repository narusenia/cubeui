// Wrong habit (Rust/Swift): an associated function without self, such as Foo.new() or Foo.defaults().
// Correct: a module function or constant: fn Foo foo_new() / const Foo FOO_DEFAULT = { ... };
// error: A method must start with an argument of the type it is a method of
struct Foo { int a; }
fn Foo Foo.defaults() => { .a = 3 };
fn void main() { Foo f = Foo.defaults(); }
