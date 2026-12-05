// Wrong habit (Rust let-else): if (catch x = f()) return; then use x as the value. `catch x = ...` binds the fault, only inside the if. Keep the optional in a variable: float? x = f(); if (catch x) return; then x is the value.
// error: 'x' could not be found, did you spell it right?
excuse NONE;
fn float? next(int i) { if (i < 0) return NONE~; return 1.5f; }
fn float use(int i) { if (catch x = next(i)) return 0; return x; }
