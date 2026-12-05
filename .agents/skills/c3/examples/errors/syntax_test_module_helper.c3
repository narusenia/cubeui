// Wrong habit: a helper with parameters in a `module x @test;` section. Every function there is a test, and tests
// take no parameters; put helpers in a section without @test (`module x_support;`) and call them with its prefix.
// error: '@test' and '@benchmark' functions may not take any parameters.
module helper_test @test;
fn int twice(int x) => x * 2;
fn void twice_doubles() { assert(twice(2) == 4); }
