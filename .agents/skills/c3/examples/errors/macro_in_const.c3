// Wrong habit (constexpr / const fn): a macro with a normal parameter in a constant's initializer.
// Its parameter is a runtime value even when the argument is constant. Correct: write the expression
// (const long X = 150 * MS;), or take a compile-time parameter: macro long ms($n) => $n * MS;
// error: The expression must be a constant value.
const long MS = 1000;
macro long ms(long n) => n * MS;
const long QUICK = ms(150);
fn void main() {}
