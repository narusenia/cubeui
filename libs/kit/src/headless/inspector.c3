// The state of a property inspector: the width of the label column, which a drag changes, and which groups are closed.
module qbui::kit::headless;
import qbui, qbui::entity, std::math, std::collections::list;

<*
 The state of a property inspector: the width of the label column, which every row shares and a drag on the line
 after a label changes, and which groups are closed. The styled kit lays one out with its `@property_inspector`,
 `@property_group` and `@property_row`; an app of its own look uses `@label_divider`. Make one with
 `property_inspector` and create it as an entity.
*>
struct PropertyInspector {
	float label_width;
	float min_label, max_label;
	List{int} closed; // the indices of the closed groups
	bool dragging;
	float anchor; // where a drag started, from the row's start
	float press_width; // the label width at the press
	Kept changed; // sent when the label column's width changes; see `on_change`
}

<* An inspector whose labels are `label_width` pixels wide, and dragged between `min_label` and `max_label`. *>
fn PropertyInspector property_inspector(float label_width = 120, float min_label = 60, float max_label = 320) {
	return { .label_width = label_width, .min_label = min_label, .max_label = max_label };
}

<* Send the message of `on` when the user drags the label column wider or narrower. *>
fn void entity::Handle{PropertyInspector}.on_change(self, Cx* cx, On on) => cx.keep(&self.peek(cx)!!.changed, on);

<* Free the message it sends and the closed groups. *>
fn void PropertyInspector.free(&self) {
	self.changed.free();
	self.closed.free();
}

<* Whether group `index` is open. *>
fn bool PropertyInspector.is_open(&self, int index) => !self.closed.contains(index);

<* Open or close group `index`, as a click on its header does. *>
fn void PropertyInspector.toggle(&self, Cx* cx, int index) {
	if (try at = self.closed.index_of(index)) {
		self.closed.remove_at(at);
	} else {
		self.closed.push(index);
	}
}

<*
 Drag the label column's width with the left button on the line after a label. The pointer is measured from the line,
 which moves with the width, so the width it had at the last layout is added back.
*>
fn void PropertyInspector.use_divider(&self, Cx* cx, PointerEvent e) {
	float from_row = e.x + self.label_width; // the line sits at the label width from the row's start
	switch (e.kind) {
		case POINTER_DOWN:
			if (e.button != qbui::LEFT_BUTTON) return cx.propagate();
			self.dragging = true;
			self.anchor = from_row;
			self.press_width = self.label_width;
		case POINTER_MOVE:
			if (!self.dragging) return cx.skip_render();
			float w = math::clamp(self.press_width + from_row - self.anchor, self.min_label, self.max_label);
			if (w == self.label_width) return cx.skip_render();
			self.label_width = w;
			cx.send(self.changed);
		case POINTER_UP:
			if (!self.dragging) return cx.skip_render();
			self.dragging = false;
		default:
	}
}

<* Whether a row's property is animated, and whether it has a key at the current time. *>
enum KeyState {
	NONE, // not animated: no button
	OFF, // animated, no key now
	ON, // a key now
}

<*
 The line after a row's label, with `style`, holding the body: a drag on it with the left button changes the label
 column's width of `handle`, as `use_divider` does.
*>
macro void @label_divider(Cx* cx, entity::Handle{PropertyInspector} handle, Style style; @body()) {
	cx.@div(
		style,
		cx.on_pointer_down(handle, &PropertyInspector.use_divider),
		cx.on_pointer_move(handle, &PropertyInspector.use_divider),
		cx.on_pointer_up(handle, &PropertyInspector.use_divider)
	) {
		@body();
	};
}
