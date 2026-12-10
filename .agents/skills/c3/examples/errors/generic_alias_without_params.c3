// Wrong habit (C++ `template<class T> using`): alias a generic type without its parameters to re-export it.
// Correct: alias one instance (`alias IntBox = foo::Box{int};`), or declare the generic part in the
// exporting module itself (`module bar <Type>;` beside `module bar;`) so `bar::Box{int}` works.
// error: 'Box' is a generic struct, did you forget the parameters '{ ... }'?
module foo <Type>;
struct Box { Type value; }
module bar;
import foo;
alias Box = foo::Box;
