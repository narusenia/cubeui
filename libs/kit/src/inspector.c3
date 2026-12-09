// A property inspector in the kit's look: rows of a label and an editor, the labels in one column whose width is
// dragged, in groups that collapse, with a keyframe button on the rows of animated properties.
module qbui::kit;
import qbui, qbui::entity, std::math;

<* The state of a property inspector; see `kit::headless::PropertyInspector`. *>
alias PropertyInspector = headless::PropertyInspector;
<* Whether a row's property is animated, and whether it has a key now; see `kit::headless::KeyState`. *>
alias KeyState = headless::KeyState;

<* An inspector whose labels are `label_width` pixels wide, and dragged between `min_label` and `max_label`. *>
fn PropertyInspector property_inspector(float label_width = 120, float min_label = 60, float max_label = 320) {
	return headless::property_inspector(label_width, min_label, max_label);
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
		headless::@label_divider(cx, handle, divider) {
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
