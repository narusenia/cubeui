// Element handlers: the on_* macros that make them, and how elements keep them.
module qbui;
import qbui::message, qbui::entity, qbui::event_handler, qbui::event_handler_with;

<* Messages an element sends when the pointer acts on it; they live in the view's element arena. *>
struct Handlers {
	Envelope* click; // the left button went down and up on the element
	Envelope* right_click;
	Envelope* middle_click;
	Envelope* double_click; // the second click of a double click, sent after its `click`
	Envelope* enter; // the pointer moved onto the element or one of its children
	Envelope* leave; // the pointer left the element and its children
	EventHandler* hover; // gets `true` on entering, `false` on leaving
	EventHandler* pointer_down;
	EventHandler* pointer_move;
	EventHandler* pointer_up;
	EventHandler* scroll;
	Envelope* focus; // the element took the focus
	Envelope* blur; // the element lost the focus
	KeyBinding* keys; // on_key chords, in the order they were given
	EventHandler* key_down;
	EventHandler* key_up;
	EventHandler* text;
	Payload* drag; // the value a drag of this element carries
	EventHandler* drop; // takes dropped values of its `event_type`
	Envelope* dismiss; // a popup: a press outside it or Escape
}

<* A value carried by a drag, as bytes of its type. *>
struct Payload @private {
	typeid type;
	char[] bytes;
}

<* Paths of files dropped on the window, as `on_drop` handlers that take them get them; valid for the frame. *>
struct Paths {
	String[] paths;
}

<* One `on_key` handler: the message for a key chord. *>
struct KeyBinding @private {
	Chord chord;
	Envelope* envelope;
	KeyBinding* next;
}

<* Copies a handler's method (and argument) with `event` into one message in `allocator`. *>
alias BindFn = fn void*(Allocator allocator, void* method, void* event);

<* A method of the rendering entity that gets the event: made at render time, bound to an event when one comes. *>
struct EventHandler @private {
	uint index;
	uint generation;
	typeid type;
	DeliverFn deliver;
	BindFn bind;
	void* method; // the method and its argument, in the element arena
	typeid event_type; // the type of the event the method gets
	String label; // the method as written, for the message log
}

<* The message that runs the handler with `event`, copied into `allocator`. *>
fn Envelope EventHandler.envelope(&self, Allocator allocator, void* event) {
	return {
		.index = self.index,
		.generation = self.generation,
		.type = self.type,
		.deliver = self.deliver,
		.msg = self.bind(allocator, self.method, event),
		.label = self.label,
	};
}

<* How far the wheel scrolled over an element, as `on_scroll` gets it. *>
struct ScrollEvent {
	float dx, dy; // in logical pixels; positive moves toward the end (right, down)
	float x, y; // the pointer, from the element's top-left corner
}

<* Which input a handler answers. *>
enum HandlerKind @private {
	CLICK,
	RIGHT_CLICK,
	MIDDLE_CLICK,
	DOUBLE_CLICK,
	ENTER,
	LEAVE,
	HOVER,
	POINTER,
	POINTER_DOWN,
	POINTER_MOVE,
	POINTER_UP,
	SCROLL,
	FOCUS,
	BLUR,
	KEY,
	KEY_DOWN,
	KEY_UP,
	TEXT,
	DRAG,
	DROP,
	DISMISS,
}

<* A handler made by an `on_*` macro, passed to an element macro after its style. *>
struct On {
	HandlerKind kind;
	Envelope* envelope; // in the element arena; null for handlers that get an event
	EventHandler* event;
	KeyBinding* binding;
	Payload* payload;
}

<*
 The message of an `On` from `cx.on_click` or `cx.handler`, kept past the render that made it: what a component sends
 when something happens, such as a slider whose value changed. `cx.keep` sets it, `cx.send` queues it, and `free`
 lets it go.
*>
struct Kept {
	Allocator allocator;
	Envelope envelope; // no deliver = nothing to send; its message is owned
}

<* Keep a copy of the message of `on` in `kept`, in place of what it held; an `on` without one empties it. *>
fn void Cx.keep(&self, Kept* kept, On on) {
	if (!on.envelope) return kept.free();
	Envelope e = *on.envelope;
	e.next = null;
	if (e.size) {
		// renders keep the same handler again and again: reuse the copy when the size matches
		bool reuse = kept.envelope.size == e.size && kept.allocator == self.app.allocator;
		void* msg = reuse ? kept.envelope.msg : alloc::malloc(self.app.allocator, e.size);
		mem::copy(msg, e.msg, e.size);
		e.msg = msg;
		if (!reuse) kept.free();
	} else {
		kept.free();
	}
	*kept = { self.app.allocator, e };
}

<* Queue the kept message, if there is one. *>
fn void Cx.send(&self, Kept kept) {
	if (kept.envelope.deliver) queue(self.app, kept.envelope);
}

<* Free the kept message. *>
fn void Kept.free(&self) {
	if (self.envelope.size) alloc::free(self.allocator, self.envelope.msg);
	*self = { };
}

<*
 A handler for an element's arguments: when the element is clicked with the left button, send `msg` to the entity
 rendering it, or with two arguments `(handle, msg)`, to `handle`. A method is a handler too, run in place of the
 update: of the rendering entity, `cx.@div(BUTTON, cx.on_click(&Demo.toggle)) { ... };`, or with one argument
 `cx.on_click(&Demo.move, RIGHT)`; or of another, `cx.on_click(self.list, &List.remove, i)`.
*>
macro On Cx.on_click(&self, ...) @nodiscard => { .kind = CLICK, .envelope = new_envelope(self, ...$vaarg) };

<*
 A handler that is not a click: the same message or method as `on_click` takes, for a menu item's `.on`, a toast's
 `on_action` or `guard_close`; given an `On`, that `On`. Given to an element, it answers the left button, as
 `on_click` does. A component's notifications take its arguments as they are:
 `self.volume.on_change(cx, &Main.volume_changed)`.
*>
macro On Cx.handler(&self, ...) @nodiscard {
	$if $vaarg.len == 1 &&& $Typeof($vaarg[0])::typeid == On::typeid:
		return $vaarg[0];
	$else
		return { .kind = CLICK, .envelope = new_envelope(self, ...$vaarg) };
	$endif
}

<* As `on_click`, when the element is clicked with the right button. *>
macro On Cx.on_right_click(&self, ...) @nodiscard => { .kind = RIGHT_CLICK, .envelope = new_envelope(self, ...$vaarg) };

<* As `on_click`, when the element is clicked with the middle button (the wheel). *>
macro On Cx.on_middle_click(
	&self,
	...
) @nodiscard => { .kind = MIDDLE_CLICK, .envelope = new_envelope(self, ...$vaarg) };

<* As `on_click`, on the second click of a double click. *>
macro On Cx.on_double_click(
	&self,
	...
) @nodiscard => { .kind = DOUBLE_CLICK, .envelope = new_envelope(self, ...$vaarg) };

<* As `on_click`, when the pointer moves onto the element. *>
macro On Cx.on_enter(&self, ...) @nodiscard => { .kind = ENTER, .envelope = new_envelope(self, ...$vaarg) };

<* As `on_click`, when the pointer leaves the element. *>
macro On Cx.on_leave(&self, ...) @nodiscard => { .kind = LEAVE, .envelope = new_envelope(self, ...$vaarg) };

<*
 A handler for an element's arguments: when the pointer enters or leaves the element, run a method of the rendering
 entity with whether it is over it now: `cx.on_hover(&Row.hovered, i)` runs
 `fn void Row.hovered(&self, Cx* cx, int i, bool over)`.
*>
macro On Cx.on_hover(&self, ...) @nodiscard {
	return { .kind = HOVER, .event = event_handler(self, bool, ...$vaarg) };
}

<*
 A handler for an element's arguments: when a pointer button goes down on the element, run a method of the rendering
 entity with the PointerEvent, its position from the element's top-left corner. The element then gets the moves and
 the release (`on_pointer_move`, `on_pointer_up`), also outside it, until the button goes up. With a handle first, the
 method is of that entity, as with `on_click`: `cx.on_pointer_down(self.dock, &Dock.drag, i)`; every handler of an
 event takes this form.
*>
macro On Cx.on_pointer_down(&self, ...) @nodiscard {
	return { .kind = POINTER_DOWN, .event = event_handler(self, PointerEvent, ...$vaarg) };
}

<*
 As `on_pointer_down`, when the pointer moves: over the element, or anywhere while a press on the element lasts.
*>
macro On Cx.on_pointer_move(&self, ...) @nodiscard {
	return { .kind = POINTER_MOVE, .event = event_handler(self, PointerEvent, ...$vaarg) };
}

<* As `on_pointer_down`, when a button goes up over the element, or anywhere after a press on it. *>
macro On Cx.on_pointer_up(&self, ...) @nodiscard {
	return { .kind = POINTER_UP, .event = event_handler(self, PointerEvent, ...$vaarg) };
}

<*
 `on_pointer_down`, `on_pointer_move` and `on_pointer_up` in one, all running the same method, which tells them apart
 by `event.kind`: the usual handler of a drag, `cx.on_pointer(&Slider.use_pointer)`.
*>
macro On Cx.on_pointer(&self, ...) @nodiscard {
	return { .kind = POINTER, .event = event_handler(self, PointerEvent, ...$vaarg) };
}

<*
 A handler for an element's arguments: when the wheel scrolls over the element, run a method of the rendering entity
 with the ScrollEvent. The innermost element under the pointer with one takes the wheel; scroll regions outside it
 do not move.
*>
macro On Cx.on_scroll(&self, ...) @nodiscard {
	return { .kind = SCROLL, .event = event_handler(self, ScrollEvent, ...$vaarg) };
}

<* As `on_click`, when the element takes the focus: pressed, reached with Tab, or given it with `cx.focus`. *>
macro On Cx.on_focus(&self, ...) @nodiscard => { .kind = FOCUS, .envelope = new_envelope(self, ...$vaarg) };

<*
 As `on_click`, for a popup (`cx.@popup`): when a press lands outside it, or Escape is pressed while it is the top one.
*>
macro On Cx.on_dismiss(&self, ...) @nodiscard => { .kind = DISMISS, .envelope = new_envelope(self, ...$vaarg) };

<* As `on_click`, when the element loses the focus. *>
macro On Cx.on_blur(&self, ...) @nodiscard => { .kind = BLUR, .envelope = new_envelope(self, ...$vaarg) };

<*
 A handler for an element's arguments: as `on_click`, when the chord `keys` (such as "primary+s", as `chord` reads
 it) is pressed while the element or one inside it has the focus, or, without a focused element, for the root
 element. An element takes any number; they come before its `on_key_down`. A key held down sends it again. A string
 that is not a chord stops the app.
*>
macro On Cx.on_key(&self, String keys, ...) @nodiscard {
	KeyBinding* b = alloc::new(
		self.elements,
		KeyBinding,
		{ .chord = chord(keys)!!, .envelope = new_envelope(self, ...$vaarg) }
	);
	return { .kind = KEY, .binding = b };
}

<*
 A handler for an element's arguments: as `on_key`, sending the message of `on`, a handler made by `on_click` or the
 like, so a component given one handler answers both the pointer and the keyboard:
 `cx.@div(style, on, cx.key_sends("enter", on)) { ... };`. A string that is not a chord stops the app; an `on` that
 sends no message (`{ }`, or a handler of another kind) makes the key do nothing.
*>
fn On Cx.key_sends(&self, String keys, On on) {
	KeyBinding* b = alloc::new(self.elements, KeyBinding, { .chord = chord(keys)!!, .envelope = on.envelope });
	return { .kind = KEY, .binding = b };
}

<*
 A handler for an element's arguments: when a key goes down while the element or one inside it has the focus, run a
 method of the rendering entity with the KeyEvent. The innermost element with a handler for the key takes it; the
 method calls `cx.propagate()` to pass it to the next one up, and keys no one takes scroll the window.
*>
macro On Cx.on_key_down(&self, ...) @nodiscard {
	return { .kind = KEY_DOWN, .event = event_handler(self, KeyEvent, ...$vaarg) };
}

<* As `on_key_down`, when a key goes up. *>
macro On Cx.on_key_up(&self, ...) @nodiscard {
	return { .kind = KEY_UP, .event = event_handler(self, KeyEvent, ...$vaarg) };
}

<*
 As `on_key_down`, for typed text and an input method's composition, as a TextEvent. Text input is on while the
 focused element's entity shows an element with `.text_caret`.
*>
macro On Cx.on_text(&self, ...) @nodiscard {
	return { .kind = TEXT, .event = event_handler(self, TextEvent, ...$vaarg) };
}

<*
 For an element's arguments: the element can be dragged, carrying a copy of `value`. A drag starts when the pointer
 moves a few pixels with the left button down, so a click is still a click; a translucent copy of the element follows
 the pointer, and elements whose `on_drop` takes the value's type show their `.drop_over` colors under it.
*>
macro On Cx.drag(&self, value) @nodiscard {
	var $Value = $Typeof(value);
	$Value* copy = alloc::new(self.elements, $Value, value);
	Payload* p = alloc::new(self.elements, Payload, { .type = $Value::typeid, .bytes = ((char*)copy)[:$Value::size] });
	return { .kind = DRAG, .payload = p };
}

<*
 A handler for an element's arguments: when a dragged value of the type of the method's last parameter is dropped on
 the element, run the method with it: `cx.on_drop(&Board.drop, column)` runs
 `fn void Board.drop(&self, Cx* cx, int column, CardId card)`. A method that takes `Paths` gets files dropped from the
 system. The innermost element under the pointer that takes the type gets it.
*>
macro On Cx.on_drop(&self, ...) @nodiscard {
	var $Method = $Typeof($vaarg[$Typeof($vaarg[0])::kind == FUNC ? 0 : 1]); // after a handle, if one comes first
	var $Value = $Typefrom($Method::params[$Method::params.len - 1].type);
	return { .kind = DROP, .event = event_handler(self, $Value, ...$vaarg) };
}

<* Attach `on` to the current element. *>
fn void Cx.attach(&self, On on) {
	if (!self.parent.on) self.parent.on = alloc::new(self.elements, Handlers);
	Handlers* h = self.parent.on;
	switch (on.kind) {
		case CLICK: h.click = on.envelope;
		case RIGHT_CLICK: h.right_click = on.envelope;
		case MIDDLE_CLICK: h.middle_click = on.envelope;
		case DOUBLE_CLICK: h.double_click = on.envelope;
		case ENTER: h.enter = on.envelope;
		case LEAVE: h.leave = on.envelope;
		case HOVER: h.hover = on.event;
		case POINTER:
			h.pointer_down = on.event;
			h.pointer_move = on.event;
			h.pointer_up = on.event;
		case POINTER_DOWN: h.pointer_down = on.event;
		case POINTER_MOVE: h.pointer_move = on.event;
		case POINTER_UP: h.pointer_up = on.event;
		case SCROLL: h.scroll = on.event;
		case FOCUS: h.focus = on.envelope;
		case BLUR: h.blur = on.envelope;
		case KEY:
			KeyBinding** last = &h.keys;
			while (*last) last = &(*last).next;
			*last = on.binding;
		case KEY_DOWN: h.key_down = on.event;
		case KEY_UP: h.key_up = on.event;
		case TEXT: h.text = on.event;
		case DRAG: h.drag = on.payload;
		case DROP: h.drop = on.event;
		case DISMISS: h.dismiss = on.envelope;
	}
}

// Attach the handlers an element macro got after its style.
macro void attach_all(Cx* cx, ...) @private {
	$for var $i = 0; $i < $vaarg.len; $i++:
		$assert $Typeof($vaarg[$i])::typeid == On::typeid : "after the style, an element takes only cx.on_* handlers";
		cx.attach($vaarg[$i]);
	$endfor
}

<*
 `msg` for the update of the entity of this context, copied into its element arena.
 @require self.elements != null : "call it in render"
 @require self.app.entities.slots[self.entity].message == $Typeof(msg)::typeid : "the entity's update takes another type"
*>
macro Envelope Cx.envelope(&self, msg) => envelope_in(self, self.elements, msg);

<*
 `msg` for the update of the entity of this context, copied into `allocator`.
 @require cx.app.entities.slots[cx.entity].message == $Typeof(msg)::typeid : "the entity's update takes another type"
*>
macro Envelope envelope_in(Cx* cx, Allocator allocator, msg) @private {
	entity::Slot* slot = &cx.app.entities.slots[cx.entity];
	return {
		.index = cx.entity,
		.generation = slot.generation,
		.type = slot.value.type,
		.deliver = slot.update,
		.msg = alloc::clone(allocator, msg),
		.size = $Typeof(msg)::size,
		.label = $Typeof(msg)::name,
		.describe = &message::describe{$Typeof(msg), $Typeof(msg)},
	};
}

// `(msg)` for the entity rendering, `(handle, msg)`, or a method with its argument if any: of the entity rendering
// (`&T.method`, `&T.method, arg`) or of another (`handle, &T.method`, `handle, &T.method, arg`).
macro Envelope* new_envelope(Cx* cx, ...) @private {
	$assert $vaarg.len >= 1 && $vaarg.len <= 3 : "a handler takes one to three arguments";
	$if $Typeof($vaarg[0])::kind == FUNC:
		var $Type = $Typefrom($Typeof($vaarg[0])::params[0].type.inner);
		entity::Slot* slot = &cx.app.entities.slots[cx.entity];
		assert(slot.value.type == $Type::typeid, "a method handler of %s for an entity of another type", $Type::name);
		Envelope* e = method_envelope(cx, cx.entity, slot.generation, ...$vaarg);
		e.label = $stringify($vaarg[0]);
		return e;
	$else
		$if $vaarg.len == 1:
			return alloc::new(cx.elements, Envelope, cx.envelope($vaarg[0]));
		$else
			$if $Typeof($vaarg[1])::kind == FUNC:
				// a stale handle is fine: the message is dropped on delivery
				$assert $Typeof($vaarg[0])
					== Handle{$Typefrom($Typeof($vaarg[1])::params[0].type.inner)} : "the handle is not of the method's type";
				Envelope* e = method_envelope(cx, $vaarg[0].index, $vaarg[0].generation, ...$vaarg[1..]);
				e.label = $stringify($vaarg[1]);
				return e;
			$else
				$assert $vaarg.len == 2 : "a handle takes a message or a method with its argument";
				return alloc::new(cx.elements, Envelope, $vaarg[0].envelope(cx.elements, $vaarg[1]));
			$endif
		$endif
	$endif
}

// `method` of the entity at `index`, and its argument if it takes one, as a message in the element arena.
macro Envelope* method_envelope(Cx* cx, uint index, uint generation, method, ...) @private {
	var $Type = $Typefrom($Typeof(method)::params[0].type.inner); // the method's self
	Envelope e = { .index = index, .generation = generation, .type = $Type::typeid };
	$assert $vaarg.len <= 1 : "a method handler takes at most one argument";
	// assigning to the handler's own type makes a method of another shape a compile error
	$if $vaarg.len == 0:
		handler::Method{$Type} m = method;
		e.deliver = &handler::call{$Type};
		e.msg = alloc::clone(cx.elements, m);
		e.size = $Typeof(m)::size;
	$else
		var $Arg = $Typefrom($Typeof(method)::params[2].type);
		handler::MethodWith{$Type, $Arg} m = method;
		e.deliver = &handler::call_with{$Type, $Arg};
		e.msg = alloc::clone(cx.elements, (handler::Call{$Type, $Arg}) { m, $vaarg[0] });
		e.size = handler::Call{$Type, $Arg}::size;
		e.describe = &handler::describe_call{$Type, $Arg};
	$endif
	return alloc::new(cx.elements, Envelope, e);
}

// A method of the entity rendering, or of the entity of a handle before it, and the method's argument if it takes one,
// as a handler of `$Event`s in the element arena.
macro EventHandler* event_handler(Cx* cx, $Event, ...) @private {
	$if $Typeof($vaarg[0])::kind == FUNC:
		var $Type = $Typefrom($Typeof($vaarg[0])::params[0].type.inner);
		entity::Slot* slot = &cx.app.entities.slots[cx.entity];
		assert(slot.value.type == $Type::typeid, "a method handler of %s in the render of another type", $Type::name);
		return method_event_handler(cx, $Event, cx.entity, slot.generation, ...$vaarg);
	$else
		$assert $vaarg.len >= 2 && $Typeof($vaarg[1])::kind == FUNC : "a handle takes a method";
		// a stale handle is fine: the event is dropped on delivery
		$assert $Typeof($vaarg[0])
			== Handle{$Typefrom($Typeof($vaarg[1])::params[0].type.inner)} : "the handle is not of the method's type";
		return method_event_handler(cx, $Event, $vaarg[0].index, $vaarg[0].generation, ...$vaarg[1..]);
	$endif
}

// `method` of the entity at `index`, and its argument if it takes one, as a handler of `$Event`s.
macro EventHandler* method_event_handler(Cx* cx, $Event, uint index, uint generation, method, ...) @private {
	var $Type = $Typefrom($Typeof(method)::params[0].type.inner); // the method's self
	EventHandler h = {
		.index = index,
		.generation = generation,
		.type = $Type::typeid,
		.event_type = $Event::typeid,
		.label = $stringify(method),
	};
	$assert $vaarg.len <= 1 : "a method handler takes at most one argument before the event";
	// assigning to the handler's own type makes a method of another shape a compile error
	$if $vaarg.len == 0:
		event_handler::Method{$Type, $Event} m = method;
		h.deliver = &event_handler::call{$Type, $Event};
		h.bind = &event_handler::bind{$Type, $Event};
		h.method = alloc::clone(cx.elements, m);
	$else
		var $Arg = $Typefrom($Typeof(method)::params[2].type);
		event_handler_with::Method{$Type, $Arg, $Event} m = method;
		h.deliver = &event_handler_with::call{$Type, $Arg, $Event};
		h.bind = &event_handler_with::bind{$Type, $Arg, $Event};
		h.method = alloc::clone(cx.elements, (event_handler_with::Bound{$Type, $Arg, $Event}) { m, $vaarg[0] });
	$endif
	return alloc::new(cx.elements, EventHandler, h);
}

module qbui::event_handler <Type, Event>;
import qbui;

<* A method of `Type` that gets an `Event`: `fn void Paint.stroke(&self, Cx* cx, PointerEvent e)`. *>
alias Method = fn void(Type*, Cx*, Event);

<* A method and the event it runs with, queued as one message. *>
struct Call {
	Method method;
	Event event;
}

<* The DeliverFn for a Call. *>
fn void call(void* entity, Cx* cx, void* msg) {
	Call* c = msg;
	c.method((Type*)entity, cx, c.event);
}

<* The BindFn for a Method. *>
fn void* bind(Allocator allocator, void* method, void* event) {
	return alloc::clone(allocator, (Call) { *(Method*)method, *(Event*)event });
}

module qbui::event_handler_with <Type, Arg, Event>;
import qbui;

<*
 A method of `Type` that takes an `Arg` and gets an `Event`: `fn void List.drag(&self, Cx* cx, int i, PointerEvent e)`.
*>
alias Method = fn void(Type*, Cx*, Arg, Event);

<* A method and its argument, kept by the element until an event comes. *>
struct Bound {
	Method method;
	Arg arg;
}

<* A method, its argument and the event, queued as one message. *>
struct Call {
	Method method;
	Arg arg;
	Event event;
}

<* The DeliverFn for a Call. *>
fn void call(void* entity, Cx* cx, void* msg) {
	Call* c = msg;
	c.method((Type*)entity, cx, c.arg, c.event);
}

<* The BindFn for a Bound. *>
fn void* bind(Allocator allocator, void* method, void* event) {
	Bound* b = method;
	return alloc::clone(allocator, (Call) { b.method, b.arg, *(Event*)event });
}
