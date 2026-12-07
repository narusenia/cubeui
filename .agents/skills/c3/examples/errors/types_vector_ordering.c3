// Wrong habit: ordering vectors with `<`. Use iv.comp_lt(jv) (also comp_le/gt/ge/eq/ne).
// error: Vector types can only be tested for equality
fn bool f(int[<2>] iv, int[<2>] jv) => iv < jv;
