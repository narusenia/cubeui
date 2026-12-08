// Messages are queued and handled in send order at the start of a frame, so an update never runs inside another.
module qbui::message;
import qbui;

<* Hands `msg` to the update method of the entity at `entity`. *>
alias DeliverFn = fn void(void* entity, Cx* cx, void* msg);

<* Writes `value` as text to `out`, for the debugging tools. *>
alias DescribeFn = fn void(DString* out, void* value);

<* A queued message and the entity it goes to. *>
struct Envelope {
	uint index;
	uint generation;
	typeid type;
	DeliverFn deliver;
	void* msg; // copy in the App's message arena, or in an element arena until queued
	sz size; // bytes of `msg`; set for messages of elements, which the App copies when it queues them
	Envelope* next; // delivered after this one when its handler calls cx.propagate(); in the message arena
	String label; // for the message log: the message's type or the handler as written, such as "&Counter.inc"
	DescribeFn describe; // writes `msg` for the message log; null when there is nothing to show
}

module qbui::message <Type, Msg>;
import qbui;

<* The DeliverFn for messages of type `Msg` to entities of type `Type`. *>
fn void deliver(void* entity, Cx* cx, void* msg) {
	$if $defined(Type.update):
		((Type*)entity).update(cx, *(Msg*)msg);
	$endif
}

<* The DescribeFn for messages of type `Msg`. *>
fn void describe(DString* out, void* msg) => out.appendf("%s", *(Msg*)msg);

// Method handlers live in modules of their own: every function of a generic module is compiled for each instance,
// so a `deliver` for the handler's argument type would call `update` with the wrong type.
module qbui::handler <Type>;
import qbui;

<* A method of `Type` used as a handler: `cx.on_click(&Demo.toggle)`. *>
alias Method = fn void(Type*, Cx*);

<* The DeliverFn for a Method: runs it on the entity. *>
fn void call(void* entity, Cx* cx, void* msg) => (*(Method*)msg)((Type*)entity, cx);

module qbui::handler <Type, Arg>;
import qbui;

<* A method of `Type` that takes an `Arg`, used as a handler: `cx.on_click(&Demo.move, RIGHT)`. *>
alias MethodWith = fn void(Type*, Cx*, Arg);

<* A method handler and its argument, queued as one message. *>
struct Call {
	MethodWith method;
	Arg arg;
}

<* The DeliverFn for a Call: runs the method on the entity with the argument. *>
fn void call_with(void* entity, Cx* cx, void* msg) {
	Call* c = msg;
	c.method((Type*)entity, cx, c.arg);
}

<* The DescribeFn for a Call: its argument. *>
fn void describe_call(DString* out, void* msg) => out.appendf("%s", ((Call*)msg).arg);
