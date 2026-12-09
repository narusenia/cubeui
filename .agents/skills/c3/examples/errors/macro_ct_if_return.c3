// A `return` inside `$if` does not remove the code after `$endif`: it is still checked for every instantiation, so
// a parameter index that only the other case has is out of range. Put the rest in `$else`, or split the two cases
// into macros of their own.
// error: An index of '1' is out of range, a value of 0 was expected.
module app;

fn void one(int a) {
}

macro int arity(f) {
	$if $Typeof(f)::params.len == 1:
		return 1;
	$endif
	var $Second = $Typefrom($Typeof(f)::params[1].type);
	return 2;
}

fn void main() {
	arity(&one);
}
