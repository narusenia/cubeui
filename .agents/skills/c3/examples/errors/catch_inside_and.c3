// Wrong habit: `catch` as one operand of `&&` (`if (n > 0 && catch f())`). It must be the whole condition: nest the ifs,
// `if (n > 0) { if (catch f()) ... }`, or test the result with `@catch(f())`.
// error: 'catch' can only be used in if/while conditionals or defer, it cannot be used standalone.
excuse NEG;
fn int? parse(int x) { if (x < 0) return NEG~; return x; }
fn void main(String[] args) { if (args.len > 0 && catch parse(-1)) return; }
