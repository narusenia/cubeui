// Coroutine stacks: memory reserved from the system, with a guard page below that stops a program which overflows.
module synx;
import std::core::mem::vm;

<* The size of a coroutine's stack when none is given, in bytes; only the pages it touches take memory. *>
const sz DEFAULT_STACK = 256 * 1024;

<* A stack reserved from the system: `size` bytes that can be written, above a guard page that cannot. *>
struct Stack {
	char* base; // the guard page; the stack starts above it
	sz guard; // the guard's size, in bytes
	sz size; // in bytes, whole pages
}

<* Reserve a stack of at least `size` bytes, rounded up to whole pages, above a guard page. Free it with `free`. *>
fn Stack? stack_new(sz size = DEFAULT_STACK) {
	sz guard = vm::aligned_alloc_size(1);
	size = vm::aligned_alloc_size(size);
	char* base = vm::alloc(guard + size, PROTECTED)!;
	if (catch err = vm::commit(base + guard, size)) {
		(void)vm::release(base, guard + size);
		return err~;
	}
	return { base, guard, size };
}

<* The address just past the stack's highest byte, where a push starts; 16-byte aligned. *>
fn char* Stack.top(&self) => self.base + self.guard + self.size;

<* Give the stack back to the system. *>
fn void Stack.free(&self) {
	if (self.base) (void)vm::release(self.base, self.guard + self.size);
	*self = { };
}
