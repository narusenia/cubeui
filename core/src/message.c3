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
fn void deliver(void* entity, Cx* cx, void* msg) => ((Type*)entity).update(cx, *(Msg*)msg);

module cubeui::message <Type>;
import cubeui;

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
