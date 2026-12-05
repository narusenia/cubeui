// Wrong habit: naming a type like a std generic (List, HashMap) in a submodule; it hides the import in the parent module.
// error: 'List' is not a generic type
module app;
import std::collections::list;
fn void main() { List{int} xs; xs.free(); }

module app::sub;
struct List { int n; }
