// Wrong habit (from the docs): `$assignable(value, Type)`. It does not exist; write `$defined(Type x = value)`.
// error: could not be found
macro bool @fits($Type) => $assignable(1, $Type);
fn void f() { bool b = @fits(int); }
