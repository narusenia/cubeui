// Wrong habit: rely on inference from the assigned-to type inside another generic module.
// Inside `module wrap <Type>`, `Box{Item} b = boxes::make(...)` does not infer `make{Item}`: the generic context
// differs from the callee's. Correct: boxes::make{Item}(...).
// error: 'make' is a generic macro. It was initialized in a generic context that didn't match its definition, so explicit parameters are needed.
module boxes <Elem>;
struct Box { Elem value; }
macro Box make(Elem value) => { value };

module wrap <Type>;
import boxes;
struct Item { Type value; }
fn Box{Item} wrap_it(Type v) {
	Box{Item} b = boxes::make((Item) { v });
	return b;
}

module app;
import wrap;
fn void main() { wrap::wrap_it{int}(3); }
