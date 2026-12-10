// Futures: a value a coroutine waits for, which a promise completes from any thread through the scheduler's inbox.
module synx;
import std::thread;

// Where a promise's value goes. The scheduler keeps the cells, under `inbox_lock`.
struct FutureCell @private {
	uint generation;
	bool used;
	bool completed;
	bool abandoned; // its waiter was interrupted, so a value that comes is freed
	uint waiter;
	uint waiter_generation;
	uint waiter_seq;
	void* value; // a copy of the value, from the libc allocator, which any thread may use
	void* free_value; // fn void(Value), or null
	DropFn drop; // calls `free_value` with the value at `value`
}

// Frees the value at `value` with `free_value`, which takes it by value.
alias DropFn @private = fn void(void* free_value, void* value);

<* Free a value that nobody will take, with the cell's free function, and give its copy back; under `inbox_lock`. *>
fn void drop_cell_value(FutureCell* cell) @private {
	if (!cell.value) return;
	if (cell.free_value) cell.drop(cell.free_value, cell.value);
	alloc::free(&allocators::LIBC_ALLOCATOR, cell.value);
	cell.value = null;
}

<* A new cell, under `inbox_lock`. *>
fn uint new_cell(Scheduler* self, void* free_value, DropFn drop) @private {
	uint index;
	if (try free = self.free_cells.pop()) {
		index = free;
	} else {
		index = (uint)self.cells.len();
		self.cells.push({ });
	}
	FutureCell* cell = &self.cells[index];
	*cell = { .generation = cell.generation, .used = true, .free_value = free_value, .drop = drop };
	return index;
}

<* Give a cell back, under `inbox_lock`; its value must have been taken or freed. *>
fn void free_cell(Scheduler* self, uint index) @private {
	FutureCell* cell = &self.cells[index];
	*cell = { .generation = cell.generation + 1 };
	self.free_cells.push(index);
}

<* Make ready the coroutines whose promises were completed since the last poll. *>
fn void take_inbox(Scheduler* self) @private {
	self.inbox_lock.lock();
	defer self.inbox_lock.unlock();
	foreach (index : self.inbox) {
		FutureCell* cell = &self.cells[index];
		if (!cell.used || !cell.waiter) continue;
		Coroutine* co = self.slots[cell.waiter];
		if (co.generation == cell.waiter_generation) make_ready(co, cell.waiter_seq);
	}
	self.inbox.clear();
}

<*
 Bind `promise` to a new future of the running coroutine's scheduler; `free` frees a value nobody waits for any more.
*>
macro future(promise, free = null) => promise.bind(free);

module synx <Value>;
import std::thread;

<* What frees a value that came after its waiter was gone. *>
alias ValueFreeFn @if(Value::typeid != void::typeid) = fn void(Value);

<*
 The sending end of a future: completed once, from any thread. A handle, so copies are safe: only the first completion
 counts. Made with `synx::future(&promise)`.
*>
struct Promise {
	Scheduler* scheduler;
	uint cell;
	uint generation;
	ValueFreeFn free @if(Value::typeid != void::typeid); // frees a value that is not taken
}

<* The waiting end of a promise, awaited in the coroutine that made it. *>
struct Future {
	Scheduler* scheduler;
	uint cell;
	uint generation;
}

<* Bind the promise to a new future of the running coroutine's scheduler; use `synx::future(&promise)`. *>
fn Future? Promise.bind(&self, ValueFreeFn free = null) @if(Value::typeid != void::typeid) {
	Scheduler* s = running()!.scheduler;
	s.inbox_lock.lock();
	defer s.inbox_lock.unlock();
	uint index = new_cell(s, (void*)free, &drop_value);
	*self = { s, index, s.cells[index].generation, free };
	return { s, index, s.cells[index].generation };
}

fn void drop_value(void* free, void* value) @private @if(Value::typeid != void::typeid) {
	((ValueFreeFn)free)(*(Value*)value);
}

<*
 Complete the future with `value` and wake the host, from any thread. False when the future was completed already, or
 its waiter was interrupted: then the value is freed with the future's `free` function, if it has one.
*>
fn bool Promise.complete(self, Value value) @if(Value::typeid != void::typeid) {
	Scheduler* s = self.scheduler;
	if (!s) return false;
	s.inbox_lock.lock();
	FutureCell* cell = &s.cells[self.cell];
	if (!cell.used || cell.generation != self.generation || cell.completed || cell.abandoned) {
		if (cell.used && cell.generation == self.generation && cell.abandoned) free_cell(s, self.cell);
		s.inbox_lock.unlock();
		if (self.free) self.free(value);
		return false;
	}
	Value* copy = alloc::new(&allocators::LIBC_ALLOCATOR, Value);
	*copy = value;
	cell.value = copy;
	cell.completed = true;
	s.inbox.push(self.cell);
	// under the lock, so the host cannot free the scheduler between the push and the wake
	if (s.wake) s.wake(s.wake_data);
	s.inbox_lock.unlock();
	return true;
}

<*
 Wait for the promise's value. An interrupted wait gives up the future: a value that comes later is freed, and
 `complete` returns false.
*>
fn Value? Future.await(self) @if(Value::typeid != void::typeid) {
	Coroutine* me = running()!;
	Scheduler* s = self.scheduler;
	if (!s) return STALE_TASK~;
	while (true) {
		s.inbox_lock.lock();
		FutureCell* cell = &s.cells[self.cell];
		if (!cell.used || cell.generation != self.generation) {
			s.inbox_lock.unlock();
			return STALE_TASK~;
		}
		if (cell.completed) {
			Value* copy = cell.value;
			Value value = *copy;
			alloc::free(&allocators::LIBC_ALLOCATOR, copy);
			cell.value = null;
			free_cell(s, self.cell);
			s.inbox_lock.unlock();
			return value;
		}
		cell.waiter = me.index;
		cell.waiter_generation = me.generation;
		cell.waiter_seq = begin_wait(me);
		s.inbox_lock.unlock();
		if (catch err = suspend(me)) {
			s.inbox_lock.lock();
			cell = &s.cells[self.cell];
			if (cell.completed) {
				// completed before the interrupt took effect: nobody takes the value now
				drop_cell_value(cell);
				free_cell(s, self.cell);
			} else {
				cell.abandoned = true;
				cell.waiter = 0;
			}
			s.inbox_lock.unlock();
			return err~;
		}
	}
}
