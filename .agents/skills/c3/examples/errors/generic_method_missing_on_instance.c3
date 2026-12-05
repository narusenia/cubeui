// Wrong habit (C++ templates, where unused members are not instantiated): every function of a generic module is
// checked for every instance, used or not. Gate the ones that need more of `Type` with `@if($defined(...))`.
// error: There is no member or method 'speak' on 'int'
module box <Type>;
struct Box { Type v; }
fn void Box.speak(&self) => self.v.speak();
module m;
import box;
struct Dog { int a; }
fn void Dog.speak(&self) {}
fn void f() { Box{int} a; Box{Dog} d; d.speak(); }
