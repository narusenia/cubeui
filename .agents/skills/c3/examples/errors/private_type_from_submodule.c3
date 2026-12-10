// Wrong habit (Rust `pub(crate)`, Java package-private): expect `@private` to reach submodules such as tests.
// Correct: keep the type public, or name it only inside its own module; fields of a private type can still be
// read through a public struct from anywhere.
// error: The struct 'Hidden' in bar is '@private' and not visible from other modules.
module bar;
struct Hidden @private { int x; }
struct Open { Hidden h; }
module bar::sub;
import bar;
fn int peek(bar::Open* o) { Hidden h = o.h; return h.x; }
