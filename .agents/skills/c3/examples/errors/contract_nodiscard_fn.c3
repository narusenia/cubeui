// `@nodiscard` works on functions too, not only macros: a bare call is an error.
// error: The called function is marked @nodiscard
fn int make() @nodiscard => 1;
fn void f() { make(); }
