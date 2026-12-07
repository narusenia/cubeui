// Lambdas: `fn (x) => ...` takes its parameter types from the target alias; they capture nothing.
// Function-pointer aliases may carry default arguments, named by the alias's parameter names.
// expect: 6 9 7
import std::io;

alias IntFn = fn int(int x);
alias Step = fn int(int value, int by = 1);

fn int apply(IntFn f, int v) => f(v);

fn int add(int a, int b) => a + b;

fn void main()
{
	int doubled = apply(fn (x) => x * 2, 3);              // types inferred from IntFn
	int squared = apply(fn int(int x) { return x * x; }, 3);   // the explicit form
	Step s = &add;
	io::printfn("%d %d %d", doubled, squared, s(value: 6));   // `by` defaults to 1
}
