// `.` dereferences one or two pointer levels (`p.x` on Foo* and Foo**), not three: write (*ppp).x.
// error: There is no member or method 'x' on 'Pt*'
struct Pt { int x; }
fn void f(Pt*** ppp) { ppp.x = 1; }
