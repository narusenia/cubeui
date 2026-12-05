// Positional values and `.field = value` in one struct initializer (as C allows). Use one form or the other.
// error: You’re using both named and unnamed values in the same initializer
struct Transition { int duration; int ease; bool layout; }
const Transition T = { 100, 2, .layout = true };
