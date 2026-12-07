// Split panes: two panes side by side or one above the other, with a splitter the pointer drags between them, and
// docked panels with tabs that collapse and open again.
module qbui::kit;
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
 out with `kit::@split`.
*>
struct Split {
	bool vertical;
	SplitPane sized;
	float size;
	float min, min_other;
	bool collapsed;
	Measure area; // the split's size from the last layout
	float grab; // where the pointer took the splitter, from its top-left
	float laid; // the size the splitter was last laid out at, which pointer positions are measured from
	bool dragging;
}

<* A split whose `sized` pane is `size` logical pixels along the axis. *>
fn Split split(float size, float min = 80, float min_other = 80, SplitPane sized = FIRST, bool vertical = false) {
	return { .vertical = vertical, .sized = sized, .size = size, .min = min, .min_other = min_other };
}

<* The size the sized pane gets in the split's room, within both minimums; the room comes from the last layout. *>
fn float Split.shown_size(&self) {
	float room = self.vertical ? self.area.h : self.area.w;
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

<* The splitter between the panes. *>
fn void Split.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	cx.box(
		{
			.w = self.vertical ? 0 : SPLITTER,
			.h = self.vertical ? SPLITTER : 0,
			.bg = t.border,
			.hover = { .bg = t.focus },
			.pressed = { .bg = t.focus },
			.cursor = self.vertical ? NS_RESIZE : EW_RESIZE,
		},
		cx.on_pointer_down(&Split.drag),
		cx.on_pointer_move(&Split.drag),
		cx.on_pointer_up(&Split.drag)
	);
}

<*
 Lay out the split `handle` with the style (it grows by default): the body renders pane 0 (left or top), then pane 1,
 each in its own box, with the splitter between them.
 `kit::@split(cx, self.sidebar; int pane) { if (pane == 0) cx.view(self.files); else cx.view(self.editor); };`
*>
macro void @split(Cx* cx, entity::Handle{Split} handle, Style style = { .grow = 1 }; @body(int pane)) {
	Split* s = handle.get(cx)!!; // read, so that a drag lays the panes out again
	style.flex = s.vertical ? COLUMN : ROW;
	style.measure = &s.area;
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

<*
 A docked panel: a header with tabs and a button labelled `hide` that collapses `split`, the split it is the sized
 pane of, over the body, which shows the selected tab's page. Choosing a tab runs the method the arguments after
 `selected` name, as in `@tabs`, with its index.
*>
macro void @panel(
	Cx* cx,
	entity::Handle{Split} split,
	String[] tabs,
	usz selected,
	...,
	String hide = "Hide"; @body()
) {
	Theme* t = cx.theme();
	cx.@div({ .flex = COLUMN, .grow = 1, .bg = t.surface }) {
		cx.@div({ .flex = ROW, .align = CENTER, .px = t.space, .gap = t.space }) {
			cx.@div({ .grow = 1 }) {
				@tabs(cx, tabs, selected, ...$vaarg);
			};
			button(cx, hide, cx.on_click(split, SplitToggle.TOGGLE), GHOST);
		};
		cx.@div({ .flex = COLUMN, .grow = 1, .clip = true }) {
			@body();
		};
	};
}

<* What a split's update takes: collapse or open its sized pane, as a button elsewhere asks. *>
enum SplitToggle {
	TOGGLE,
}

<* Collapse the sized pane, or open it again. *>
fn void Split.update(&self, Cx* cx, SplitToggle msg) => self.collapsed = !self.collapsed;
