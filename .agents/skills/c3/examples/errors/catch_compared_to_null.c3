// Wrong habit: testing a failure with `@catch(f()) != null`, as for a pointer. `@catch` returns a `fault`, which is
// not compared with null: use `!@ok(f())`, or `@catch(f()) == NEG` for one fault.
// error: You cannot cast 'void*' to 'fault'.
excuse NEG;
fn int? parse(int x) { if (x < 0) return NEG~; return x; }
fn void main() { assert(@catch(parse(-1)) != null); }
