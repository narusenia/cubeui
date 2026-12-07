// Wrong habit: a hex literal above int::max into an int. It is a uint; use uint, or cast (int)0xFF000000.
// error: out of range for 'int'
fn void f() { int c = 0xFF000000; }
