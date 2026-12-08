// A struct holding an instance of a generic over itself, when the generic module gates a function with
// `@if($defined(Type.method))`: the @if asks for Node's methods while Node is still being laid out.
// Fix: put the condition inside the body, `fn void stop_of(void* p) { $if $defined(Type.stop): ... $endif }`.
// The failure depends on declaration order, so across files it can pass on one OS and fail on another.
// error: Recursive definition of 'Node'.
module app;

module holder <Type>;
struct Handle {
	uint index;
}
fn void stop_of(void* p) @if($defined(Type.stop)) => ((Type*)p).stop();

module app;
import holder;
struct Node {
	holder::Handle{Node} me;
}
fn void Node.stop(&self) {
}
fn void main() {
	Node n;
	holder::stop_of{Node}(&n);
}
