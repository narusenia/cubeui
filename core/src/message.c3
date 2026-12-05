// Messages are queued and handled in send order at the start of a frame, so an update never runs inside another.
module cubeui::message;
import cubeui;

<* Hands `msg` to the update method of the entity at `entity`. *>
alias DeliverFn = fn void(void* entity, Cx* cx, void* msg);

<* A queued message and the entity it goes to. *>
struct Envelope {
	uint index;
	uint generation;
	typeid type;
	DeliverFn deliver;
	void* msg; // copy in the App's message arena
}

module cubeui::message <Type, Msg>;
import cubeui;

<* The DeliverFn for messages of type `Msg` to entities of type `Type`. *>
fn void deliver(void* entity, Cx* cx, void* msg) @if($defined(Type.update)) => ((Type*)entity).update(cx, *(Msg*)msg);

<* A method of `Type` that takes a `Msg`, used as a handler: `cx.on_click(&Demo.move, RIGHT)`. *>
alias MethodWith = fn void(Type*, Cx*, Msg);

<* A method handler and its argument, queued as one message. *>
struct Call {
	MethodWith method;
	Msg arg;
}

<* The DeliverFn for a Call: runs the method on the entity with the argument. *>
fn void call_with(void* entity, Cx* cx, void* msg) {
	Call* c = msg;
	c.method((Type*)entity, cx, c.arg);
}

module cubeui::message <Type>;
import cubeui;

<* A method of `Type` used as a handler: `cx.on_click(&Demo.toggle)`. *>
alias Method = fn void(Type*, Cx*);

<* The DeliverFn for a Method: runs it on the entity. *>
fn void call(void* entity, Cx* cx, void* msg) => (*(Method*)msg)((Type*)entity, cx);

<* The DeliverFn for key events to entities of type `Type`. *>
fn void deliver_key(
	void* entity,
	Cx* cx,
	void* event
) @if($defined(Type.key)) => ((Type*)entity).key(cx, *(KeyEvent*)event);

<* The DeliverFn for pointer events to entities of type `Type`. *>
fn void deliver_pointer(
	void* entity,
	Cx* cx,
	void* event
) @if($defined(Type.pointer)) => ((Type*)entity).pointer(cx, *(PointerEvent*)event);

<* The DeliverFn for text events to entities of type `Type`. *>
fn void deliver_text(
	void* entity,
	Cx* cx,
	void* event
) @if($defined(Type.text)) => ((Type*)entity).text(cx, *(TextEvent*)event);
