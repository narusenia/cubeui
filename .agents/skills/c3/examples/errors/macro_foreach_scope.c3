// Wrong habit: a local declared directly in a `$foreach` body. The body is not a scope; wrap it in `{ }`.
// error: would shadow a previous declaration
struct Pair { int a; int b; }
fn void f()
{
	Pair p;
	$foreach $m : Pair::members:
		int v = p.$m;
	$endforeach
}
