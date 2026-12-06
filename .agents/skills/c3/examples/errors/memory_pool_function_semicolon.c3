// Wrong habit: a `;` after a function body written `=> @pool() { ... }`. A `@pool() { ... };` statement inside a
// function ends with `;`, but as a function body the block ends the declaration: `fn T f() => @pool() { ... }`.
// error: ';' wasn't expected here, try removing it.
fn int f() => @pool() {
	return 1;
};
