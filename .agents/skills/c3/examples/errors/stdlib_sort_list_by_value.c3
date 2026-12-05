// Wrong habit: passing a List to sort::quicksort by value. Pass a pointer (`&list`) or a slice.
// error: Expected a list passed by reference or be a slice
import std::sort, std::collections::list;
fn void f() { List{int} l; sort::quicksort(l); }
