// Wrong habit: a library macro that builds the name of a constant in the caller's module with $eval.
// $eval resolves names where the macro is written, so the caller's constant needs an import there.
// Correct: pass the constant itself, or define the macro in the caller's module.
// error: If so please add 'import app'.
module lib;
macro @defaults($Type) => $eval($$str_upper($Type::name) +++ "_DEFAULTS");

module app;
import lib;
struct Spring { float stiffness; }
const Spring SPRING_DEFAULTS = { .stiffness = 170 };
fn void main() { Spring s = lib::@defaults(Spring); }
