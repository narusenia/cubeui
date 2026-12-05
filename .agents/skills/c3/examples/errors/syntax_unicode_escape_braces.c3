// Wrong habit (Rust/JS/Swift): "\u{...}" escapes. C3 takes exactly four hex digits after \u and eight after \U.
// error: Invalid escape in string.
fn void f() { String s = "\u{e000}"; }
