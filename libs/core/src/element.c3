module qbui;
import flex, text, qbui::message, std::math;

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
	TextRun[] runs; // set for styled text; lives in the view's element arena
	Image image; // set for image elements; width 0 = none
	CanvasDraw* canvas; // set for canvas elements
	IconData* icon; // set for icon elements
	ShaderFill* shader; // set for shader elements
	Popup* popup; // set for popups: laid out, drawn and hit apart from the tree they are made in
	uint entity; // slot index of the entity whose render made the element
	uint view_index; // set by cx.view: the slot of the child view that takes this element's place
	uint view_generation; // 0 = not a mount
	Look look; // colors and fade drawn in place of the style's while `looked`, from run_transitions
	bool looked;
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

<*
 Text with runs painted their own way, as for syntax colors: `cx.styled_text(code, runs, { .font_size = 13 });`, with
 handlers after the style. Bytes outside every run look as in `text`.
 @require is_sorted(runs) : "runs are sorted by start and do not overlap"
*>
macro void Cx.styled_text(&self, String s, TextRun[] runs, Style style = { }, ...) {
	self.open(style, $$FILE, $$LINE);
	attach_all(self, ...$vaarg);
	self.parent.text = s.copy(self.elements);
	self.parent.runs = alloc::clone_slice(self.elements, runs);
	self.close();
}

<* Formatted text: `cx.textf("%d left", n, style: { .color = ... });` The text is formatted into this render's arena. *>
macro void Cx.textf(&self, String format, ..., Style style = { }) @format(1) {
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
 Lay out the tree under `root` in a `width` x `height` box: `qbui::layout(root, w, h, &app.fonts)`. Text is measured
 with the fonts given, if any; scratch memory comes from the temp allocator, or from an allocator given after the
 fonts. The older form with the allocator before the fonts, `layout(root, w, h, tmem, &app.fonts)`, still works and is
 deprecated.
*>
macro void layout(Element* root, float width, float height, ...) {
	$if $vaarg.len > 0 &&& $Typeof($vaarg[0])::typeid == Allocator::typeid:
		$if $vaarg.len > 1:
			layout_with(root, width, height, $vaarg[1], $vaarg[0]);
		$else
			layout_with(root, width, height, null, $vaarg[0]);
		$endif
	$else
		layout_with(root, width, height, ...$vaarg);
	$endif
}

<* Lay out the tree under `root` in a `width` x `height` box, as `layout` does. *>
fn void layout_with(Element* root, float width, float height, Fonts* fonts = null, Allocator scratch = tmem) {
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
	place_popups(root, width, height, scratch, fonts);
}

// Top-down, popups left out: move each element with an x or y offset, with its children; then clamp each scroll region's position
// to its content and move its descendants by it. Offsets are left out of the content a region scrolls over.
fn void apply_moves(Element* e) @private {
	if (e.style.x || e.style.y) move(e, e.style.x, e.style.y);
	Measure* measure = e.style.measure;
	if (measure && (measure.w != e.rect.w || measure.h != e.rect.h)) {
		measure.w = e.rect.w;
		measure.h = e.rect.h;
		measure.changed = true;
	}
	Scroll* scroll = e.style.scroll;
	if (scroll) {
		flex::Edges padding = e.style.layout().padding;
		float right = e.rect.x;
		float bottom = e.rect.y;
		for (Element* c = e.first_child; c; c = c.next) {
			if (c.popup) continue; // placed later, over the window, not in the content
			right = math::max(right, c.rect.x + c.rect.w);
			bottom = math::max(bottom, c.rect.y + c.rect.h);
		}
		scroll.max_x = math::max(0f, right + padding.right - e.rect.x - e.rect.w);
		scroll.max_y = math::max(0f, bottom + padding.bottom - e.rect.y - e.rect.h);
		if (scroll.view_w != e.rect.w || scroll.view_h != e.rect.h) scroll.resized = true;
		scroll.view_w = e.rect.w;
		scroll.view_h = e.rect.h;
		float x = math::clamp(scroll.x, 0f, scroll.max_x);
		float y = math::clamp(scroll.y, 0f, scroll.max_y);
		if (x != scroll.x
			|| y != scroll.y) scroll.resized = true; // rows picked for the old position may be out of view
		scroll.x = x;
		scroll.y = y;

		for (Element* c = e.first_child; c; c = c.next) if (!c.popup) move(c, -scroll.x, -scroll.y);
	}

	// popups are moved once `place_popups` has placed them
	for (Element* c = e.first_child; c; c = c.next) if (!c.popup) apply_moves(c);
}

fn void move(Element* e, float dx, float dy) @private {
	e.rect.x += dx;
	e.rect.y += dy;
	for (Element* c = e.first_child; c; c = c.next) move(c, dx, dy);
}

fn void count_elements(Element* e, uint* count) @private {
	(*count)++;
	for (Element* c = e.first_child; c; c = c.next) if (!c.popup) count_elements(c, count);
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
	for (Element* c = e.first_child; c; c = c.next) if (!c.popup) children++;
	uint[] child_indexes = alloc::new_array(scratch, uint, children);
	uint k = 0;
	for (Element* c = e.first_child; c; c = c.next) if (!c.popup) child_indexes[k++] = to_nodes(
		c,
		nodes,
		order,
		next,
		scratch,
		fonts
	);

	nodes[index] = { .style = e.style.layout(), .children = child_indexes };
	if (e.image.width || e.icon) {
		float[<2>] size = e.icon ? icon_size(e, fonts) : image_size(e.image, &e.style);
		nodes[index].style.width = size.x;
		nodes[index].style.height = size.y;
	}
	if (e.text.len && fonts && fonts.loaded) {
		nodes[index].measure = &measure_text;
		text::Font* font = fonts.get(e.text_font());
		float size = e.text_size(default_size(fonts));
		nodes[index].data = alloc::new(
			scratch,
			TextLeaf,
			{ font, e.text, size, e.line_spacing(font, size), e.style.nowrap, e.style.ellipsis, e.style.max_lines }
		);
	}
	return index;
}
