// Docked panels in the kit's look.
module qbui::kit;
import qbui, qbui::entity, qbui::kit::headless;

<* Panels in groups of tabs that the user rearranges by dragging; see `kit::headless::Dock`. *>
alias Dock = headless::Dock;

<* Where a dragged tab lands on a group. *>
alias DockSide = headless::DockSide;

<* A panel or a document of a dock; see `kit::headless::DockPanel`. *>
alias DockPanel = headless::DockPanel;

<* How `@dock` draws a dock; see `kit::headless::DockLook`. *>
alias DockLook = headless::DockLook;

<* Makes a dock's look from the theme, on each render. *>
alias DockLookOf = headless::DockLookOf;

<* An empty dock with one group, whose lists are in `allocator`; free it with `free`. *>
fn Dock dock(Allocator allocator = mem) => headless::dock(allocator);

<*
 Send the message of `on` (from `cx.on_click`) when a document's close button or a middle click on its tab asks to
 close it; `dock.closing` is the document. Call it in the render that lays out the dock:
 `kit::on_dock_close(cx, self.dock, cx.on_click(&Main.close_document));`
*>
fn void on_dock_close(Cx* cx, entity::Handle{Dock} handle, On on) => headless::on_dock_close(cx, handle, on);

<*
 The kit's look of a dock, as `@tab_strip` draws tabs: the shown one on the background like the page under it with a
 line in the primary color across its top, muted titles on the others, 1 px lines in the border color between groups
 and under the tabs, documents' tabs with an icon, a modified dot, a detail and a close button, toggle buttons in
 stripes on the surface color, sheets on the background with a shadow, and where a dragged tab would go outlined in the
 primary color.
*>
fn DockLook dock_look(Theme* t) {
	Style toggle = {
		.w = 28,
		.h = 28,
		.align = CENTER,
		.justify = CENTER,
		.rounded = t.radius.md,
		.color = t.muted,
		.hover = { .bg = t.hover },
		.cursor = POINTER,
	};
	Style shown_toggle = toggle;
	shown_toggle.bg = t.selection;
	shown_toggle.color = t.text;
	// the tab strip's look on the strip's surface color: tabs without a color of their own
	TabStripLook tabs = tab_strip_look(t);
	tabs.tab.bg = { };
	tabs.shown_tab.hover = { };
	tabs.shown_icon = tabs.icon;
	return {
		.tab_strip = tabs,
		.strip = { .h = TAB_STRIP_HEIGHT, .bg = t.surface },
		.rule = { .h = 1, .bg = t.border },
		.label = { .flex = ROW, .align = CENTER, .grow = 1, .gap = t.space * 1.5f, .px = t.space * 2.5f },
		.document_strip = {
			.h = TAB_STRIP_HEIGHT,
			.bg = t.surface,
			.scroll_bar = { .width = 3, .color = t.muted.alpha(64) },
		},
		.stripe = { .align = CENTER, .gap = t.space, .py = t.space * 1.5f, .px = t.space, .bg = t.surface },
		.toggle = toggle,
		.shown_toggle = shown_toggle,
		.toggle_icon = { .w = 16 },
		.tip = {
			.px = t.space * 2,
			.py = t.space,
			.bg = t.popover,
			.border = 1,
			.border_color = t.border,
			.rounded = t.radius.sm,
			.shadow = t.shadow,
		},
		.tip_text = { .font_size = t.font_size.sm, .color = t.text, .nowrap = true },
		.sheet = { .w = 320, .h = 240, .bg = t.background, .border = 1, .border_color = t.border, .shadow = t.shadow },
		.pinned = { .w = 320, .h = 240, .bg = t.background },
		.sheet_header = {
			.flex = ROW,
			.align = CENTER,
			.h = TAB_STRIP_HEIGHT,
			.gap = t.space * 1.5f,
			.pl = t.space * 2.5f,
			.pr = t.space,
			.bg = t.surface,
		},
		.pin_button = {
			.w = 22,
			.h = 22,
			.my = (TAB_STRIP_HEIGHT - 22) / 2,
			.mr = t.space,
			.align = CENTER,
			.justify = CENTER,
			.rounded = t.radius.sm,
			.color = t.muted,
			.hover = { .bg = t.hover },
			.cursor = POINTER,
		},
		.pin = qbui::icon(Lucide.PIN),
		.unpin = qbui::icon(Lucide.PIN_OFF),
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
 Lay out the dock `handle` with the style (it grows by default) in `look_of`, or in `dock_look` of the theme: the body
 renders the page of the panel with the id it gets, as `kit::headless::@dock` does.
 `kit::@dock(cx, self.dock ; String id) { if (id == "files") cx.view(self.files); ... };`
*>
macro void @dock(
	Cx* cx,
	entity::Handle{Dock} handle,
	Style style = { .grow = 1 },
	DockLookOf look_of = null; @body(String id)
) {
	DockLook look = look_of ? look_of(cx.theme()) : dock_look(cx.theme());
	headless::@dock(cx, handle, look, style ; String id) {
		@body(id);
	};
}
