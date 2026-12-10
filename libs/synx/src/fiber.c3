// Fibers: a function on a stack of its own, stopped and resumed by hand; the scheduler's coroutines stand on them.
module synx;

<* The function a fiber runs, with the argument given to `Fiber.init`. *>
alias FiberFn = fn void(void* arg);

<* A function running on a stack of its own, which `suspend` stops and `resume` goes on with. *>
struct Fiber {
	Stack stack;
	void* sp; // the fiber's stack pointer while it is suspended
	void* back; // the stack pointer of the code that resumed it, while it runs
	FiberFn f;
	void* arg;
	bool done; // its function returned
	char* reserved_top; // where the bytes `start` left at the top of the stack begin
}

<*
 Make a fiber that runs `f(arg)` on a new stack of at least `stack_size` bytes when first resumed. The fiber must not
 move in memory while it runs or is suspended. Free it with `free`.
*>
fn void? Fiber.init(&self, FiberFn f, void* arg = null, sz stack_size = DEFAULT_STACK) {
	self.start(stack_new(stack_size)!, f, arg);
}

<*
 Make a fiber on `stack`, which it owns from now on, that runs `f(arg)` when first resumed. The top `reserve` bytes of
 the stack are left out of the fiber's frames, at `self.reserved()`, for the caller's data.
*>
fn void Fiber.start(&self, Stack stack, FiberFn f, void* arg = null, sz reserve = 0) {
	*self = { .stack = stack, .f = f, .arg = arg };
	self.reserved_top = self.stack.top() - mem::aligned_offset(reserve, 16);
	self.sp = first_frame(&self.stack, (StartFn)&fiber_main, self.reserved_top);
}

<* The bytes `start` left at the top of the stack, 16-byte aligned. *>
fn void* Fiber.reserved(&self) => self.reserved_top;

<*
 Run the fiber until it calls `suspend` or its function returns.
 @require !self.done : "the fiber has ended"
*>
fn void Fiber.resume(&self) {
	switch_stack(&self.back, self.sp, self);
}

<* From the fiber's own function: stop here and go back to the code that resumed it, until it resumes again. *>
fn void Fiber.suspend(&self) {
	switch_stack(&self.sp, self.back, self);
}

<* Give the fiber's stack back to the system. A fiber that has not ended skips its remaining code and defers. *>
fn void Fiber.free(&self) {
	self.stack.free();
}

fn void fiber_main(Fiber* self) @noreturn @private {
	self.f(self.arg);
	self.done = true;
	switch_stack(&self.sp, self.back, self);
	unreachable("an ended fiber was resumed");
}
