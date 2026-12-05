// A macro that gives a constant for a constant argument and still takes a runtime value: an expression
// parameter (#n) with @safemacro, so it needs no @ in its name. A plain parameter (long n) is never constant,
// and a $n parameter rejects runtime values. std's time::ms() is a function with a contract, so not constant.
module const_or_runtime;
import std::io, std::time;

macro Duration ms(long #n) @safemacro => #n * time::MS;

const Duration QUICK = ms(150);

fn void main(String[] args)
{
	long n = args.len + 9;
	io::printfn("%d %d", (long)QUICK, (long)ms(n));
	$if $reflect(QUICK).is_const:
		io::printn("QUICK is constant");
	$endif
}
// expect: 150000 10000
// expect: QUICK is constant
