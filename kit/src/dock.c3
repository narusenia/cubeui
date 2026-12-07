// Docked panels in the kit's look.
module qbui::kit;
import qbui, qbui::entity, qbui::kit::headless;

<* Panels in groups of tabs that the user rearranges by dragging; see `kit::headless::Dock`. *>
alias Dock = headless::Dock;

<* Where a dragged tab lands on a group. *>
alias DockSide = headless::DockSide;

<* An empty dock with one group, whose lists are in `allocator`; free it with `free`. *>
fn Dock dock(Allocator allocator = mem) => headless::dock(allocator);

<*
 The kit's look of a dock: tabs on the surface color, the shown one on the background like the page under it, 1 px
 lines in the border color between groups, and where a dragged tab would go outlined in the primary color.
*>
fn DockLook dock_look(Theme* t) {
	return {
		.strip = { .flex = ROW, .h = TAB_STRIP_HEIGHT, .bg = t.surface },
		.tab = {
			.flex = ROW,
			.align = CENTER,
			.gap = t.space * 1.5f,
			.px = t.space * 2.5f,
			.hover = { .bg = t.hover },
			.cursor = POINTER,
		},
		.shown_tab = {
			.flex = ROW,
			.align = CENTER,
			.gap = t.space * 1.5f,
			.px = t.space * 2.5f,
			.bg = t.background,
			.cursor = POINTER
		},
		.icon = { .w = t.font_size.sm + 2, .color = t.muted },
		.title = { .color = t.text, .font_size = t.font_size.sm + 1, .nowrap = true },
		.splitter = { .bg = t.border, .hover = { .bg = t.focus } },
		.preview = {
			.bg = t.primary.alpha(40),
			.border = 1,
			.border_color = t.primary.alpha(160),
			.rounded = t.radius.md
		},
	};
}

<*
 Lay out the dock `handle` with the style (it grows by default) in the kit's look: the body renders the page of the
 panel with the id it gets, as `kit::headless::@dock` does.
 `kit::@dock(cx, self.dock ; String id) { if (id == "files") cx.view(self.files); ... };`
*>
macro void @dock(Cx* cx, entity::Handle{Dock} handle, Style style = { .grow = 1 }; @body(String id)) {
	headless::@dock(cx, handle, dock_look(cx.theme()), style ; String id) {
		@body(id);
	};
}
