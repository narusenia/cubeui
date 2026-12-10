// C3 has no comma operator: call a helper that does both instead.
module comma_operator;

fn int f(int* n) => (*n++, 3);
// error: Expected ')'.
