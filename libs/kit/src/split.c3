// Split panes in the kit's look, and docked panels with tabs that collapse and open again.
module qbui::kit;
import qbui, qbui::entity, qbui::kit::headless;

<* Two panes and the splitter between them; see `kit::headless::Split`. *>
alias Split = headless::Split;

<* Thickness of a splitter, in logical pixels. *>
const float SPLITTER = headless::SPLITTER;

<* Which pane of a split has the set size. *>
alias SplitPane = headless::SplitPane;

<* What a split's update takes: collapse or open its sized pane. *>
alias SplitToggle = headless::SplitToggle;

<* How a split draws its splitter in the app's own look; see `kit::headless::SplitSkin`. *>
alias SplitSkin = headless::SplitSkin;

<* How the kit's skin draws a split's splitter; see `kit::headless::SplitLook`. *>
alias SplitLook = headless::SplitLook;

<* Makes a split's look from the theme, on each render. *>
alias SplitLookOf = headless::SplitLookOf;

<* A split whose `sized` pane is `size` logical pixels along the axis, in the kit's look. *>
fn Split split(float size, float min = 80, float min_other = 80, SplitPane sized = FIRST, bool vertical = false) {
	Split s = headless::split(size, min, min_other, sized, vertical);
	s.skin = &split_skin;
	return s;
}

<* The kit's look of a splitter: a line in the border color that takes the focus color under the pointer. *>
fn SplitLook split_look(Theme* t) {
	return { .splitter = { .bg = t.border, .hover = { .bg = t.focus }, .pressed = { .bg = t.focus } } };
}

<* Draws a split's splitter in its `look_of`, or in `split_look` of the theme. *>
fn void split_skin(Split* self, Cx* cx) {
	SplitLook look = self.look_of ? self.look_of(cx.theme()) : split_look(cx.theme());
	headless::@splitter(cx, self, look.splitter ; bool active) {
	};
}

<*
 Lay out the split `handle` with the style (it grows by default): the body renders pane 0 (left or top), then pane 1,
 as `kit::headless::@split` does.
*>
macro void @split(Cx* cx, entity::Handle{Split} handle, Style style = { .grow = 1 }; @body(int pane)) {
	headless::@split(cx, handle, style ; int pane) {
		@body(pane);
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
