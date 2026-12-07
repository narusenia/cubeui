// Wrong habit (closures): a lambda reading a local of the enclosing function. Pass the state as a parameter.
// error: 'k' could not be found
alias IntFn = fn int(int x);
fn void f()
{
	int k = 3;
	IntFn g = fn (x) => x + k;
}
