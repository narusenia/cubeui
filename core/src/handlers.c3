// Element handlers: the on_* macros that make them, and how elements keep them.
module cubeui;
import cubeui::message;

<* Messages an element sends when the pointer acts on it; they live in the view's element arena. *>
struct Handlers {
	Envelope* click; // the left button went down and up on the element
	Envelope* right_click;
	Envelope* double_click; // the second click of a double click, sent after its `click`
	Envelope* enter; // the pointer moved onto the element or one of its children
	Envelope* leave; // the pointer left the element and its children
}

<* Which input a handler answers. *>
enum HandlerKind {
	CLICK,
	RIGHT_CLICK,
	DOUBLE_CLICK,
	ENTER,
	LEAVE,
}

<* A handler made by an `on_*` macro, passed to an element macro after its style. *>
struct On {
	HandlerKind kind;
	Envelope* envelope; // in the element arena
}

<*
 A handler for an element's arguments: when the element is clicked with the left button, send `msg` to the entity
 rendering it, or with two arguments `(handle, msg)`, to `handle`. A method of the rendering entity is a handler too,
 run in place of its update: `cx.@div(BUTTON, cx.on_click(&Demo.toggle)) { ... };`, or with one argument
 `cx.on_click(&Demo.move, RIGHT)`.
*>
macro On Cx.on_click(&self, ...) @nodiscard => { CLICK, new_envelope(self, ...$vaarg) };

<* As `on_click`, when the element is clicked with the right button. *>
macro On Cx.on_right_click(&self, ...) @nodiscard => { RIGHT_CLICK, new_envelope(self, ...$vaarg) };

<* As `on_click`, on the second click of a double click. *>
macro On Cx.on_double_click(&self, ...) @nodiscard => { DOUBLE_CLICK, new_envelope(self, ...$vaarg) };

<* As `on_click`, when the pointer moves onto the element. *>
macro On Cx.on_enter(&self, ...) @nodiscard => { ENTER, new_envelope(self, ...$vaarg) };

<* As `on_click`, when the pointer leaves the element. *>
macro On Cx.on_leave(&self, ...) @nodiscard => { LEAVE, new_envelope(self, ...$vaarg) };

<* Attach `on` to the current element. *>
fn void Cx.attach(&self, On on) {
	if (!self.parent.on) self.parent.on = alloc::new(self.elements, Handlers);
	Handlers* h = self.parent.on;
	switch (on.kind) {
		case CLICK: h.click = on.envelope;
		case RIGHT_CLICK: h.right_click = on.envelope;
		case DOUBLE_CLICK: h.double_click = on.envelope;
		case ENTER: h.enter = on.envelope;
		case LEAVE: h.leave = on.envelope;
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
macro Envelope Cx.envelope(&self, msg) {
	entity::Slot* slot = &self.app.entities.slots[self.entity];
	return {
		.index = self.entity,
		.generation = slot.generation,
		.type = slot.value.type,
		.deliver = slot.update,
		.msg = alloc::clone(self.elements, msg),
	};
}

// `(msg)` for the entity rendering, `(handle, msg)`, or a method of the entity rendering with its argument if any.
macro Envelope* new_envelope(Cx* cx, ...) @private {
	$assert $vaarg.len >= 1 && $vaarg.len <= 2 : "a handler takes one or two arguments";
	$if $Typeof($vaarg[0])::kind == FUNC:
		return method_envelope(cx, ...$vaarg);
	$else
		$if $vaarg.len == 1:
			return alloc::new(cx.elements, Envelope, cx.envelope($vaarg[0]));
		$else
			return alloc::new(cx.elements, Envelope, $vaarg[0].envelope(cx.elements, $vaarg[1]));
		$endif
	$endif
}

// `method` of the entity rendering, and its argument if it takes one, as a message in the element arena.
macro Envelope* method_envelope(Cx* cx, method, ...) @private {
	var $Type = $Typefrom($Typeof(method)::params[0].type.inner); // the method's self
	entity::Slot* slot = &cx.app.entities.slots[cx.entity];
	assert(slot.value.type == $Type::typeid, "a method handler of %s in the render of another type", $Type::name);
	Envelope e = { .index = cx.entity, .generation = slot.generation, .type = slot.value.type };
	$assert $vaarg.len <= 1 : "a method handler takes at most one argument";
	// assigning to the handler's own type makes a method of another shape a compile error
	$if $vaarg.len == 0:
		handler::Method{$Type} m = method;
		e.deliver = &handler::call{$Type};
		e.msg = alloc::clone(cx.elements, m);
	$else
		var $Arg = $Typefrom($Typeof(method)::params[2].type);
		handler::MethodWith{$Type, $Arg} m = method;
		e.deliver = &handler::call_with{$Type, $Arg};
		e.msg = alloc::clone(cx.elements, (handler::Call{$Type, $Arg}) { m, $vaarg[0] });
	$endif
	return alloc::new(cx.elements, Envelope, e);
}
