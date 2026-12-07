// Split panes: two panes side by side or one above the other, with a splitter the pointer drags between them; the
// splitter's look is the split's skin's.
module qbui::kit::headless;
import qbui, qbui::entity, std::math;

<* Thickness of a splitter, in logical pixels. *>
const float SPLITTER = 5;

<* Which pane of a split has the set size; the other takes the rest. *>
enum SplitPane {
	FIRST, // the left or top pane, such as a sidebar
	SECOND, // the right or bottom pane, such as a bottom panel
}

<*
 Two panes in a row (or a column with `vertical`) and the splitter between them. One pane, `sized`, is `size`
 logical pixels along the axis; the other takes the rest. Dragging the splitter resizes them, never below `min` and
 `min_other`. A collapsed split shows only the other pane. Make one with `split`, create it as an entity and lay it
 out with `@split`.
*>
struct Split {
	bool vertical;
	SplitPane sized;
	float size;
	float min, min_other;
	bool collapsed;
	SplitSkin skin; // renders the splitter, with `@splitter`; null = nothing
	Measure area; // the split's size from the last layout
	float inset; // its border and padding along the axis, which the panes do not get
	float grab; // where the pointer took the splitter, from its top-left
	float laid; // the size the splitter was last laid out at, which pointer positions are measured from
	bool dragging;
	bool hovered; // the pointer is over the splitter
	SplitLookOf look_of; // the look the styled kit's skin draws in, made on each render; null = `kit::split_look`
}

<* How the styled kit's skin draws a split's splitter. Make one with `kit::split_look` and change what differs. *>
struct SplitLook {
	Style splitter; // the splitter, `SPLITTER` thick across the split
}

<* Makes a split's look from the theme, on each render. *>
alias SplitLookOf = fn SplitLook(Theme* theme);

<* How a split draws the splitter between its panes: with `@splitter`. *>
alias SplitSkin = fn void(Split* self, Cx* cx);

<* A split whose `sized` pane is `size` logical pixels along the axis, without a skin. *>
fn Split split(float size, float min = 80, float min_other = 80, SplitPane sized = FIRST, bool vertical = false) {
	return { .vertical = vertical, .sized = sized, .size = size, .min = min, .min_other = min_other };
}

<* The size the sized pane gets in the split's room, within both minimums; the room comes from the last layout. *>
fn float Split.shown_size(&self) {
	float room = (self.vertical ? self.area.h : self.area.w) - self.inset;
	if (room <= 0) return math::max(self.size, self.min);
	float most = math::max(room - SPLITTER - self.min_other, self.min);
	return math::clamp(self.size, self.min, most);
}

<* Follow the pointer while the left button is held down on the splitter. *>
fn void Split.drag(&self, Cx* cx, PointerEvent event) {
	float at = self.vertical ? event.y : event.x;
	switch (event.kind) {
		case POINTER_DOWN:
			if (event.button != qbui::LEFT_BUTTON) return cx.skip_render();
			self.dragging = true;
			self.grab = at;
			self.size = self.shown_size();
			return cx.skip_render();
		case POINTER_UP:
			self.dragging = false;
			return cx.skip_render();
		default:
			if (!self.dragging) return cx.skip_render();
			// `at` is from the splitter as last laid out; every move before the next layout is measured from there
			float moved = at - self.grab;
			self.size = self.sized == FIRST ? self.laid + moved : self.laid - moved;
			self.size = self.shown_size();
	}
}

fn void Split.hover(&self, Cx* cx, bool over) {
	self.hovered = over;
}

fn void Split.render(&self, Cx* cx) {
	if (self.skin) return self.skin(self, cx);
	cx.box();
}

<*
 The splitter of a split's skin, with `style`: as thick as `SPLITTER` across the split, it follows the pointer while
 the left button is held down on it. A style without a cursor gets the resize cursor of the split's axis. The body
 renders inside it, with whether the pointer is over it or drags it, such as a thin line in a wider grip:
 `headless::@splitter(cx, self, { .justify = CENTER } ; bool active) { cx.box({ .w = 1, .bg = ... }); };`
*>
macro void @splitter(Cx* cx, Split* split, Style style; @body(bool active)) {
	if (split.vertical) {
		style.h = SPLITTER;
	} else {
		style.w = SPLITTER;
	}
	if (style.cursor == DEFAULT) style.cursor = split.vertical ? NS_RESIZE : EW_RESIZE;
	cx.@div(
		style,
		cx.on_pointer_down(&Split.drag),
		cx.on_pointer_move(&Split.drag),
		cx.on_pointer_up(&Split.drag),
		cx.on_hover(&Split.hover)
	) {
		@body(split.hovered || split.dragging);
	};
}

<*
 Lay out the split `handle` with the style (it grows by default): the body renders pane 0 (left or top), then pane 1,
 each in its own box, with the splitter between them.
 `headless::@split(cx, self.sidebar; int pane) { if (pane == 0) cx.view(self.files); else cx.view(self.editor); };`
*>
macro void @split(Cx* cx, entity::Handle{Split} handle, Style style = { .grow = 1 }; @body(int pane)) {
	Split* s = handle.get(cx)!!; // read, so that a drag lays the panes out again
	style.flex = s.vertical ? COLUMN : ROW;
	style.measure = &s.area;
	s.inset = s.vertical ? style.layout().padding.top + style.layout().padding.bottom
		: style.layout().padding.left + style.layout().padding.right;
	float size = s.shown_size();
	s.laid = size;
	cx.@div(style) {
		for (int pane = 0; pane < 2; pane++) {
			bool sized = pane == (s.sized == FIRST ? 0 : 1);
			if (sized && s.collapsed) continue;
			Style box = { .flex = COLUMN, .clip = true };
			if (sized) {
				if (s.vertical) {
					box.h = size;
				} else {
					box.w = size;
				}
			} else {
				box.grow = 1;
				if (s.vertical) {
					box.min_h = s.min_other;
				} else {
					box.min_w = s.min_other;
				}
			}
			cx.@div(box) {
				@body(pane);
			};
			if (pane == 0 && !s.collapsed) cx.view(handle);
		}
	};
}

<* What a split's update takes: collapse or open its sized pane, as a button elsewhere asks. *>
enum SplitToggle {
	TOGGLE,
}

<* Collapse the sized pane, or open it again. *>
fn void Split.update(&self, Cx* cx, SplitToggle msg) {
	self.collapsed = !self.collapsed;
	self.dragging = false; // the splitter may be gone before the button comes up
}
