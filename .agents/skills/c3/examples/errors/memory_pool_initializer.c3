// Wrong habit: `@pool() => expr` as a variable initializer. The `=>` form is only a function body
// (`fn T f() => @pool() { ... };`); in a function, declare the variable and assign it inside `@pool() { ... };`.
// error: Expected ';'
fn int g() => 1;
fn void f() { int x = @pool() => g(); }
