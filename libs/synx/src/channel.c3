// Channels: values passed between the coroutines of one thread, in order, through a buffer of any capacity.
module synx <Value>;
import std::collections::list;

// A coroutine waiting to send or receive, with where the value is on its stack.
struct ChannelWaiter @private {
	Coroutine* co; // a scheduler keeps its coroutines in place until it is freed
	uint generation;
	uint seq;
	Value* value;
	bool* done; // set when the value was handed over
	bool* listed; // cleared when it is taken off the list, so it need not touch the channel, which may be gone
}

<*
 Values sent by coroutines of one thread to others, received in the order sent. A buffer of `capacity` values lets a
 sender go on without waiting; with 0, a sender waits for a receiver. Its sender closes it; whoever made it frees it.
*>
struct Channel {
	Allocator allocator;
	Value* buffer; // a ring of `capacity` values; a pointer, since Channel{void} must compile
	sz capacity;
	sz head;
	sz count;
	List{ChannelWaiter} senders;
	List{ChannelWaiter} receivers;
	bool closed;
}

<* Make an empty, open channel with room for `capacity` values. *>
fn void Channel.init(&self, sz capacity = 0, Allocator allocator = mem) @if(Value::typeid != void::typeid) {
	*self = { .allocator = allocator };
	if (capacity) self.buffer = alloc::new_array(allocator, Value, capacity).ptr;
	self.capacity = capacity;
	self.senders.init(allocator);
	self.receivers.init(allocator);
}

<* Close the channel: sends give CLOSED, and receives give what is left, then CLOSED. *>
fn void Channel.close(&self) @if(Value::typeid != void::typeid) {
	self.closed = true;
	foreach (w : self.receivers) unlist_and_wake(w);
	self.receivers.clear();
	foreach (w : self.senders) unlist_and_wake(w);
	self.senders.clear();
}

<* Close the channel and free its memory; coroutines still waiting on it get CLOSED. *>
fn void Channel.free(&self) @if(Value::typeid != void::typeid) {
	self.close();
	if (self.buffer) alloc::free(self.allocator, self.buffer);
	self.senders.free();
	self.receivers.free();
	*self = { };
}

<*
 Send `value`: to a waiting receiver, else into the buffer, else wait until a receiver takes it. CLOSED once the
 channel is closed; CANCELLED, or a child's fault, when the wait is interrupted, and then the value was not sent.
*>
fn void? Channel.send(&self, Value value) @if(Value::typeid != void::typeid) {
	Coroutine* me = running()!;
	if (self.closed) return CLOSED~;
	if (try w = take_waiter(&self.receivers)) {
		*w.value = value;
		*w.done = true;
		wake_waiter(w);
		return;
	}
	if (self.count < self.capacity) {
		self.buffer[(self.head + self.count++) % self.capacity] = value;
		return;
	}
	bool done;
	bool listed = true;
	self.senders.push({ me, me.generation, begin_wait(me), &value, &done, &listed });
	if (catch err = suspend(me)) {
		if (done) return;
		if (listed) drop_waiter(&self.senders, me);
		return err~;
	}
	if (!done) return CLOSED~;
}

<*
 Receive the next value: from the buffer, else from a waiting sender, else wait for one. CLOSED when the channel is
 closed with nothing left; CANCELLED, or a child's fault, when the wait is interrupted.
*>
fn Value? Channel.recv(&self) @if(Value::typeid != void::typeid) {
	Coroutine* me = running()!;
	if (self.count) {
		Value value = self.buffer[self.head];
		self.head = (self.head + 1) % self.capacity;
		self.count--;
		if (try w = take_waiter(&self.senders)) {
			self.buffer[(self.head + self.count++) % self.capacity] = *w.value;
			*w.done = true;
			wake_waiter(w);
		}
		return value;
	}
	if (try w = take_waiter(&self.senders)) {
		Value value = *w.value;
		*w.done = true;
		wake_waiter(w);
		return value;
	}
	if (self.closed) return CLOSED~;
	Value value;
	bool done;
	bool listed = true;
	self.receivers.push({ me, me.generation, begin_wait(me), &value, &done, &listed });
	if (catch err = suspend(me)) {
		if (done) return value;
		if (listed) drop_waiter(&self.receivers, me);
		return err~;
	}
	if (!done) return CLOSED~;
	return value;
}

// The first waiter in `list` that still waits.
fn ChannelWaiter? take_waiter(List{ChannelWaiter}* list) @private @if(Value::typeid != void::typeid) {
	while (list.len()) {
		ChannelWaiter w = list.pop_first()!!;
		if (w.co.generation != w.generation) continue;
		*w.listed = false; // its coroutine is still inside send or recv, so the flag is still on its stack
		if (w.co.state == WAITING && w.co.wait_seq == w.seq) return w;
	}
	return CLOSED~;
}

fn void drop_waiter(List{ChannelWaiter}* list, Coroutine* me) @private @if(Value::typeid != void::typeid) {
	foreach (i, w : list) {
		if (w.co == me && w.generation == me.generation) {
			list.remove_at(i);
			return;
		}
	}
}

fn void wake_waiter(ChannelWaiter w) @private @if(Value::typeid != void::typeid) {
	if (w.co.generation == w.generation) make_ready(w.co, w.seq);
}

fn void unlist_and_wake(ChannelWaiter w) @private @if(Value::typeid != void::typeid) {
	if (w.co.generation != w.generation) return;
	*w.listed = false;
	make_ready(w.co, w.seq);
}
