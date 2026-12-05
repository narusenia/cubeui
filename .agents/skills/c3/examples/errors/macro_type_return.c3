// Wrong habit (generic functions): naming a `$Type` parameter in the macro's return type. Leave the return type out;
// declare a typed local inside and return it (`macro pick($Type, x) { $Type v = ($Type)x; return v; }`).
// error: '$Type' could not be found, did you spell it right?
macro $Type pick($Type, x) => ($Type)x;
fn void f() { int a = pick(int, 3); }
