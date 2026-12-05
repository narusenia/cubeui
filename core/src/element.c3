module cubeui;
import flex, cubeui::message, std::math;

<* One node of a view's element tree: its style, laid-out rect, links to its relatives and its source line. *>
struct Element {
	Style style;
	flex::Rect rect; // set by layout
	Element* parent;
	Element* first_child;
	Element* last_child;
	Element* next;
	String file; // where the element macro was called
	int line;
	Handlers* on; // messages sent when the pointer acts on the element; null when there are none
	String text; // set for text elements; lives in the view's element arena
	Image image; // set for image elements; width 0 = none
	uint entity; // slot index of the entity whose render made the element
	uint view_index; // set by cx.view: the slot of the child view that takes this element's place
	uint view_generation; // 0 = not a mount
	Look look; // colors and fade drawn in place of the style's while `looked`, from run_transitions
	bool looked;
}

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

<*
 A number that stays the same for the same element across renders, as long as the tree above it keeps its shape:
 made from the entity, and the source file, line and sibling position of the element and each of its ancestors, or their
 `Style.key` where it is set.
*>
fn ulong Element.key(&self) {
	ulong h = 14695981039346656037; // FNV-1a
	h = (h ^ self.entity) * 1099511628211;
	for (Element* e = self; e; e = e.parent) {
		if (e.style.key) {
			h = (h ^ e.style.key) * 1099511628211;
			continue;
		}
		uint index = 0;
		if (e.parent) for (Element* s = e.parent.first_child; s != e; s = s.next) index++;
		h = (h ^ index) * 1099511628211;
		h = (h ^ (ulong)e.line) * 1099511628211;
		h = (h ^ (ulong)(uptr)e.file.ptr) * 1099511628211; // the same call site always passes the same string
	}
	return h;
}

<* A box with children, and handlers after the style: `cx.@div({ .p = 4 }, cx.on_click(&Demo.go)) { ... };` *>
macro void Cx.@div(&self, Style style = { }, ...; @body()) {
	self.open(style, $$FILE, $$LINE);
	attach_all(self, ...$vaarg);
	@body();
	self.close();
}

<*
 Place the view of `handle`, an entity with a render method, here: its root element takes this place in the
 layout. The view renders on its own; the caller keeps the handle and releases the entity.
*>
macro void Cx.view(&self, handle) {
	self.open({ }, $$FILE, $$LINE);
	self.parent.view_index = handle.index;
	self.parent.view_generation = handle.generation;
	self.close();
}

<*
 Text that wraps to the width it gets: `cx.text("Hello", { .color = ..., .font_size = 20 });`, with handlers after the
 style.
*>
macro void Cx.text(&self, String s, Style style = { }, ...) {
	self.open(style, $$FILE, $$LINE);
	attach_all(self, ...$vaarg);
	self.parent.text = s.copy(self.elements);
	self.close();
}

<* Formatted text: `cx.textf({ .color = ... }, "%d left", n);` The text is formatted into this render's arena. *>
macro void Cx.textf(&self, Style style, String format, ...) {
	self.open(style, $$FILE, $$LINE);
	self.parent.text = string::format(self.elements, format, ...$vaarg);
	self.close();
}

<*
 A box without children, such as a spacer or a swatch: `cx.box({ .w = 8, .h = 8, .bg = ... });`, with handlers after
 the style.
*>
macro void Cx.box(&self, Style style = { }, ...) {
	self.open(style, $$FILE, $$LINE);
	attach_all(self, ...$vaarg);
	self.close();
}

<* Start a new element as the last child of the current one and make it the current one; `close` ends it. *>
fn void Cx.open(&self, Style style, String file, int line) {
	Element* e = alloc::new(
		self.elements,
		Element,
		{ .style = style, .parent = self.parent, .file = file, .line = line, .entity = self.entity }
	);

	if (!self.parent) {
		self.root = e;
	} else {
		if (self.parent.last_child) {
			self.parent.last_child.next = e;
		} else {
			self.parent.first_child = e;
		}
		self.parent.last_child = e;
	}
	self.parent = e;
}

<*
 End the current element; its parent becomes the current one again.

 @require self.parent != null : "close without open"
*>
fn void Cx.close(&self) => self.parent = self.parent.parent;

<*
 Lay out the tree under `root` in a `width` x `height` box; scratch memory comes from `scratch`. Text is measured with
 `fonts`.
*>
fn void layout(Element* root, float width, float height, Allocator scratch, Fonts* fonts = null) {
	uint count = 0;
	count_elements(root, &count);
	flex::Node[] nodes = alloc::new_array(scratch, flex::Node, count);
	flex::Rect[] rects = alloc::new_array(scratch, flex::Rect, count);
	Element*[] order = alloc::new_array(scratch, Element*, count);

	uint next = 0;
	to_nodes(root, nodes, order, &next, scratch, fonts);
	flex::compute(nodes, 0, width, height, rects);
	foreach (i, e : order) e.rect = rects[i];
	apply_moves(root);
}

// Top-down: move each element with an x or y offset, with its children; then clamp each scroll region's position
// to its content and move its descendants by it. Offsets are left out of the content a region scrolls over.
fn void apply_moves(Element* e) @private {
	if (e.style.x || e.style.y) move(e, e.style.x, e.style.y);
	Scroll* scroll = e.style.scroll;
	if (scroll) {
		flex::Edges padding = e.style.layout().padding;
		float right = e.rect.x;
		float bottom = e.rect.y;
		for (Element* c = e.first_child; c; c = c.next) {
			right = math::max(right, c.rect.x + c.rect.w);
			bottom = math::max(bottom, c.rect.y + c.rect.h);
		}
		scroll.max_x = math::max(0f, right + padding.right - e.rect.x - e.rect.w);
		scroll.max_y = math::max(0f, bottom + padding.bottom - e.rect.y - e.rect.h);
		scroll.x = math::clamp(scroll.x, 0f, scroll.max_x);
		scroll.y = math::clamp(scroll.y, 0f, scroll.max_y);

		for (Element* c = e.first_child; c; c = c.next) move(c, -scroll.x, -scroll.y);
	}

	for (Element* c = e.first_child; c; c = c.next) apply_moves(c);
}

fn void move(Element* e, float dx, float dy) @private {
	e.rect.x += dx;
	e.rect.y += dy;
	for (Element* c = e.first_child; c; c = c.next) move(c, dx, dy);
}

fn void count_elements(Element* e, uint* count) @private {
	(*count)++;
	for (Element* c = e.first_child; c; c = c.next) count_elements(c, count);
}

// Pre-order: the node index of an element is its position in `order`.
fn uint to_nodes(
	Element* e,
	flex::Node[] nodes,
	Element*[] order,
	uint* next,
	Allocator scratch,
	Fonts* fonts
) @private {
	uint index = (*next)++;
	order[index] = e;

	uint children = 0;
	for (Element* c = e.first_child; c; c = c.next) children++;
	uint[] child_indexes = alloc::new_array(scratch, uint, children);
	uint k = 0;
	for (Element* c = e.first_child; c; c = c.next) child_indexes[k++] = to_nodes(
		c,
		nodes,
		order,
		next,
		scratch,
		fonts
	);

	nodes[index] = { .style = e.style.layout(), .children = child_indexes };
	if (e.image.width) {
		float[<2>] size = image_size(e.image, &e.style);
		nodes[index].style.width = size.x;
		nodes[index].style.height = size.y;
	}
	if (e.text.len && fonts && fonts.loaded) {
		nodes[index].measure = &measure_text;
		float size = e.text_size();
		nodes[index].data = alloc::new(
			scratch,
			TextLeaf,
			{ &fonts.font, e.text, size, e.line_spacing(&fonts.font, size), e.style.nowrap, e.style.ellipsis }
		);
	}
	return index;
}
