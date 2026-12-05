// Wrong habit: the same function name in two generic modules of one name that differ in parameters.
// They share the module's namespace. Correct: give them different names (call / call_with).
// error: would shadow a previous declaration.
module gen <Type>;
fn void call(Type* t) {}

module gen <Type, Arg>;
fn void call(Type* t, Arg a) {}

module main_mod;
import gen;
fn void main() { int x; gen::call{int}(&x); }
