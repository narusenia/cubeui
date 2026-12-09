// A property inspector: rows of a label and an editor, the labels in one column whose width is dragged, in groups that
// collapse, with a keyframe button on the rows of animated properties.
module qbui::kit;
import qbui, qbui::entity, std::math;

<*
 The state of an inspector the app lays out with `@property_inspector`, `@property_group` and `@property_row`: the width
 of
 the label column, which every row shares and a drag on the line after a label changes, and which groups are closed.
 Make one with `property_inspector` and create it as an entity.
*>
struct PropertyInspector {
	float label_width;
	float min_label, max_label;
	ulong closed; // a bit for each group index below 64 that is closed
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

<* Free the message it sends. *>
fn void PropertyInspector.free(&self) => self.changed.free();

<* Whether group `index` is open. *>
fn bool PropertyInspector.is_open(&self, int index) => index >= 64 || !(self.closed & (1ul << index));

<* Open or close group `index`, as a click on its header does. *>
fn void PropertyInspector.toggle(&self, Cx* cx, int index) {
	if (index < 64) self.closed ^= 1ul << index;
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

<* Lay out an inspector of `handle` in `style`, a column of the groups and rows of the body. *>
macro void @property_inspector(Cx* cx, entity::Handle{PropertyInspector} handle, Style style = { }; @body()) {
	style.flex = COLUMN;
	cx.@div(style) {
		@body();
	};
}

<* A group of rows titled `title`, the `index`th of the inspector, which its header opens and closes. *>
macro void @property_group(Cx* cx, entity::Handle{PropertyInspector} handle, int index, String title; @body()) {
	PropertyInspector* ins = handle.get(cx)!!;
	@collapsible(cx, title, ins.is_open(index), cx.on_click(handle, &PropertyInspector.toggle, index)) {
		cx.@div({ .flex = COLUMN, .gap = cx.theme().space }) {
			@body();
		};
	};
}

<* Draw the diamond of a keyframe button: filled when `on`. *>
fn void draw_key_mark(Canvas* c, bool on) {
	float m = c.width / 2;
	float r = m - 2;
	c.begin_path();
	c.move_to(m, m - r);
	c.line_to(m + r, m);
	c.line_to(m, m + r);
	c.line_to(m - r, m);
	c.close();
	if (on) {
		c.fill(c.theme.primary);
	} else {
		c.stroke(c.theme.muted, 1.5f);
	}
}

<*
 A row of the inspector: `label` in the label column, the line that drags the column's width, the body's editor, and
 with a `key` other than NONE a keyframe button that sends the message of `on_key`.
*>
macro void @property_row(
	Cx* cx,
	entity::Handle{PropertyInspector} handle,
	String label,
	KeyState key = NONE,
	On on_key = { }; @body()
) {
	Theme* t = cx.theme();
	PropertyInspector* ins = handle.get(cx)!!;
	float h = t.font_size.md * 2;
	cx.@div({ .flex = ROW, .align = CENTER, .min_h = h }) {
		Style cell = { .w = ins.label_width, .flex = ROW, .align = CENTER, .clip = true };
		cx.@div(cell) {
			cx.text(label, { .color = t.muted, .font_size = t.font_size.sm, .nowrap = true });
		};
		Style divider = { .w = 7, .h = h, .cursor = EW_RESIZE, .flex = ROW, .justify = CENTER };
		cx.@div(
			divider,
			cx.on_pointer_down(handle, &PropertyInspector.use_divider),
			cx.on_pointer_move(handle, &PropertyInspector.use_divider),
			cx.on_pointer_up(handle, &PropertyInspector.use_divider)
		) {
			cx.box({ .w = 1, .h = h, .bg = ins.dragging ? t.focus : t.border.alpha(90) });
		};
		cx.@div({ .grow = 1, .flex = ROW, .align = CENTER, .px = t.space }) {
			@body();
		};
		if (key != NONE) {
			Style button = { .w = 20, .h = 20, .rounded = t.radius.sm, .hover = { .bg = t.hover }, .cursor = POINTER };
			headless::@button(cx, button, on_key) {
				cx.canvas({ .grow = 1 }, &draw_key_mark, key == ON);
			};
		} else {
			cx.box({ .w = 20 });
		}
	};
}
