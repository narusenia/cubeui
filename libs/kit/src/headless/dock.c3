// Docked panels: groups of tabs in nested splits, which the user rearranges by dragging tabs onto drop zones; the
// layout is saved to and read from JSON.
module qbui::kit::headless;
import qbui, qbui::entity, std::collections::list, std::collections::object, std::encoding::json, std::math;

// c3fmt off: c3fmt 0.3.4 does not know `excuse` and indents it
<* The text `Dock.load` got is JSON, but not a layout `Dock.save` writes. *>
excuse NOT_A_DOCK_LAYOUT;
// c3fmt on

<* Thickness of the line between a dock's panes, in logical pixels; the pointer takes it in a `SPLITTER` wide grip. *>
const float DOCK_LINE = 1;

<* The narrowest a dock's pane gets along a split's axis, in logical pixels. *>
const float DOCK_MIN = 60;

<* Where a dragged tab lands on a group: among its tabs, or in a new group on one side of it. *>
enum DockSide {
	MIDDLE,
	LEFT,
	RIGHT,
	TOP,
	BOTTOM,
}

<*
 Which side of a dock has a panel's toggle button: a column of them on the left or right, a row on the top or bottom.
*>
enum DockStripe {
	NONE,
	LEFT,
	RIGHT,
	TOP,
	BOTTOM,
}

<*
 A panel of a dock: its stable id, the title on its tab, and the group it is in. Its strings are the dock's copies.
*>
struct DockPanel {
	String id;
	String title;
	String detail; // a document's, muted after its title, such as the folder that tells two same names apart
	Icon icon; // before the title, and on its toggle button; zero = none
	DockStripe stripe; // the side whose stripe has its toggle button
	bool center; // the main area, such as an editor's: no tab of its own when alone, never dragged or hidden
	bool hidden; // has no tab and takes no room; its group keeps it, so it comes back where it was
	bool sheet; // shown from its stripe's side, never in a group: floating over the panes, or pinned there taking room
	bool pinned; // a sheet fixed on its side, as a column beside the panes, or a row above or below them
	bool document; // opened with `open`: it has a close button and is only in editor groups; closed = no id
	bool modified; // a document with changes not saved: a dot before its title
	int group; // the node of its group; -1 = a closed document
	int order; // place among its group's tabs, lowest first
}

<* A node of a dock's tree: a split of two nodes, or a group of tabs. *>
struct DockNode {
	bool live;
	bool split; // a split, else a group of tabs
	bool vertical; // a split's children are one above the other
	float share; // a split's room that its first child gets, from 0 to 1
	float laid; // the first child's size along the split, at the last layout
	int first, second; // a split's children
	int parent; // -1 = the root
	int shown; // a group's shown panel
	Measure area; // the node's size from the last layout
	Scroll scroll; // an editor group's strip of documents, which scrolls sideways
}

<* The value a dragged tab carries. *>
struct DockTab {
	uint dock; // the entity of the dock the tab is in
	int panel;
}

<* The value a dragged document's tab carries. *>
struct DockDocument {
	uint dock; // the entity of the dock the document is in
	int panel;
}

<* A drop zone: the group and the side of it a tab dropped there goes to. *>
struct DockZone {
	int group;
	DockSide side;
}

<*
 Panels in groups of tabs, laid out in nested splits that the user rearranges: dragging a tab to the middle of a
 group adds it there, to a side of one splits the group. Make one with `dock`, register the panels with `add`,
 create it as an entity and lay it out with `@dock`.
*>
struct Dock {
	List{DockPanel} panels;
	List{DockNode} nodes;
	int root;
	int orders; // the last order given to a tab
	int sizing; // the split whose splitter is dragged; -1 = none
	int hovered; // the split whose grip the pointer is over; -1 = none
	float grab; // where the pointer took that splitter, from its top-left
	int open_sheet; // the panel floating as a sheet; -1 = none
	int[5] pinned_shown; // by DockStripe: the pinned sheet showing on that side; -1 = none
	float[5] pinned_size; // by DockStripe: its pinned sheet's width (left, right) or height (top, bottom); 0 = the look's
	float[5] pinned_laid; // by DockStripe: that size as last laid out, which pointer moves are measured from
	DockStripe pin_sizing; // the side whose pinned sheet's line is dragged; NONE = none
	DockStripe pin_hovered; // the side whose pinned sheet's grip the pointer is over; NONE = none
	// the room between the stripes, from the last layout, which a sheet on the left or right is as tall as and one on
	// the top or bottom as wide
	Measure panes;
	int active; // the document shown last, which `open` puts the next one beside; -1 = none
	int closing; // the document whose close button or middle click sent `close_asked`; -1 = none
	Kept close_asked; // sent when a document's close button or a middle click on its tab asks to close it
	Kept changed; // sent when the user makes another document `active`; see `on_change`
	int menu_panel; // the document whose tab was right-clicked last, which sent `menu_asked`; -1 = none
	Kept menu_asked; // sent when a document's tab is right-clicked; see `on_menu`
}

<*
 Send the message of `on` (from `cx.on_click` or `cx.handler`) when a document's close button or a middle click on its
 tab asks to close it; `dock.closing` is the document. Call it in the render that lays out the dock:
 `self.dock.on_close(cx, cx.handler(&Main.close_document));`
*>
fn void entity::Handle{Dock}.on_close(self, Cx* cx, On on) => cx.keep(&self.peek(cx)!!.close_asked, on);

<*
 Send the message of `on` (from `cx.on_click` or `cx.handler`) when the user makes another document `active`: by
 clicking or dropping its tab, or closing the active one without a close handler. Changes from code send nothing.
*>
fn void entity::Handle{Dock}.on_change(self, Cx* cx, On on) => cx.keep(&self.peek(cx)!!.changed, on);

<*
 Send the message of `on` (from `cx.on_click` or `cx.handler`) when a document's tab is right-clicked, to open a
 context menu for it with `cx.show_menu`; `dock.menu_panel` is the document. Call it in the render that lays out the
 dock: `self.dock.on_menu(cx, cx.handler(&Main.tab_menu));`. Without it, a right click on a tab does nothing.
*>
fn void entity::Handle{Dock}.on_menu(self, Cx* cx, On on) => cx.keep(&self.peek(cx)!!.menu_asked, on);

<*
 How `@dock` draws a dock: styles of its parts. Its tabs take the styles of a tab strip's, which the dock look holds
 inline: `look.title` is `look.tab_strip.title`. A tool panel's tab is a `tab` or `shown_tab` holding the `marker` and
 the dock's own `label`; a document's tab holds the tab strip's `label` (`look.tab_strip.label`) with its modified dot,
 detail and close button. The tab strip's `strip`, `tabs`, `shown_icon` and add button are not used.
*>
struct DockLook {
	inline TabStripLook tab_strip; // the tabs: every tab, its icon, title and divider, and a document tab's row
	Style strip; // the row of a group's tabs
	Style rule; // a line under the strip; zero height = none
	Style label; // the row of a tool panel tab's icon and title; a document tab's is `tab_strip.label`
	Style document_strip; // the row of an editor group's tabs, which scrolls sideways under its `scroll_bar`
	// the column of toggle buttons on the left or right, apart from the panes by a line in `splitter`'s style; on the
	// top or bottom a row, with its `px` and `py` swapped
	Style stripe;
	Style toggle; // the toggle button of a panel that is not showing
	Style shown_toggle; // the toggle button of a showing panel
	Style toggle_icon; // the icon in a toggle button
	Style tip; // the popup naming a toggle button's panel
	Style tip_text; // the text in it
	// a sheet floating over the panes from its stripe's side, a column: as wide as its `w` on the left or right, as
	// tall as its `h` on the top or bottom
	Style sheet;
	// a pinned sheet: a column beside the panes as wide as its `w`, or a row above or below them as tall as its `h`
	Style pinned;
	Style sheet_header; // the row over a sheet's page: its icon, title and pin button
	Style pin_button; // pins a floating sheet on its side, or floats a pinned one again
	Icon pin; // in the pin button of a floating sheet
	Icon unpin; // in the pin button of a pinned sheet
	Style splitter; // the line between a split's children, `DOCK_LINE` thick; `.hover.bg` while its grip is hovered or dragged
	Style grip; // over the line, `SPLITTER` thick, where the pointer takes it
	Style zone; // a drop zone while a tab is dragged
	Style preview; // where a tab dropped on the zone under the pointer goes: the whole group, or a half of it
}

<* Makes a dock's look from the theme, on each render. *>
alias DockLookOf = fn DockLook(Theme* theme);

<* An empty dock with one group, whose lists are in `allocator`; free it with `free`. *>
fn Dock dock(Allocator allocator = mem) {
	Dock d = { .sizing = -1, .hovered = -1, .open_sheet = -1, .pinned_shown = { -1, -1, -1, -1, -1 } };
	d.panels.init(allocator);
	d.nodes.init(allocator);
	d.nodes.push({ .live = true, .parent = -1 });
	d.active = -1;
	d.closing = -1;
	d.menu_panel = -1;
	return d;
}

<* Free the dock's lists and its copies of the panels' strings. *>
fn void Dock.free(&self) {
	foreach (&p : self.panels) free_strings(self, p);
	self.close_asked.free();
	self.changed.free();
	self.menu_asked.free();
	self.panels.free();
	self.nodes.free();
}

<*
 Register a panel, as the last tab of the first group, with `icon` before its title if it has one, and a toggle button
 in the stripe on side `stripe`; returns its index. With `sheet`, it is never in a group: its toggle button floats it
 as a sheet over the panes from that side, and pinned it stays there as a column that takes room. The dock copies
 the strings, as `open` does.
*>
fn int Dock.add(&self, String id, String title, Icon icon = { }, DockStripe stripe = NONE, bool sheet = false) {
	int group = first_group(self, self.root);
	Allocator a = self.panels.allocator;
	self.panels.push(
		{
			.id = id.copy(a),
			.title = title.copy(a),
			.icon = icon,
			.stripe = stripe,
			.sheet = sheet,
			.group = group,
			.order = ++self.orders,
		}
	);
	int panel = (int)self.panels.len() - 1;
	if (tabs(self, group) == 1) self.nodes[group].shown = panel;
	return panel;
}

<*
 Register the center panel, the main area such as an editor's: alone in its group it has no tab, it is never dragged
 or hidden, and tabs dropped on its group split it instead of joining it. Returns its index.
*>
fn int Dock.add_center(&self, String id) {
	int panel = self.add(id, "");
	self.panels[panel].center = true;
	return panel;
}

<* Whether `panel` is showing: as a sheet, or not hidden and the shown tab of its group. *>
fn bool Dock.showing(&self, int panel) {
	DockPanel* p = &self.panels[panel];
	if (p.sheet) return p.pinned ? self.pinned_shown[p.stripe.ordinal] == panel : self.open_sheet == panel;
	return !p.hidden && self.nodes[p.group].shown == panel;
}

<*
 Hide `panel`, or show it again where it was, as the shown tab of its group. A hidden panel has no tab, and a group
 of hidden panels takes no room. The center panel is never hidden.
*>
fn void Dock.set_hidden(&self, int panel, bool hidden) {
	DockPanel* p = &self.panels[panel];
	if ((p.center || p.document) && hidden) return;
	if (p.sheet) {
		p.hidden = hidden;
		int* shown = p.pinned ? &self.pinned_shown[p.stripe.ordinal] : &self.open_sheet;
		if (!hidden) {
			*shown = panel;
		} else if (*shown == panel) {
			*shown = -1;
		}
		return;
	}
	p.hidden = hidden;
	DockNode* group = &self.nodes[p.group];
	if (!hidden) {
		group.shown = panel;
		if (p.document) self.active = panel;
	} else if (group.shown == panel) {
		int next = first_tab(self, p.group);
		if (next >= 0) group.shown = next;
	}
}

<*
 Pin the floating sheet `panel` where it floats: a column on its side beside the panes, or a row above or below them,
 taking room and showing, in place of a sheet pinned there before, which stays pinned and hidden.
*>
fn void Dock.pin(&self, Cx* cx, int panel) {
	DockPanel* p = &self.panels[panel];
	if (!p.sheet || p.pinned) return;
	p.pinned = true;
	p.hidden = false;
	if (self.open_sheet == panel) self.open_sheet = -1;
	self.pinned_shown[p.stripe.ordinal] = panel;
}

<* Float the pinned sheet `panel` over the panes again, showing. *>
fn void Dock.unpin(&self, Cx* cx, int panel) {
	DockPanel* p = &self.panels[panel];
	if (!p.pinned) return;
	p.pinned = false;
	if (self.pinned_shown[p.stripe.ordinal] == panel) self.pinned_shown[p.stripe.ordinal] = -1;
	self.open_sheet = panel;
}

<* Close the open sheet. *>
fn void Dock.close_sheet(&self, Cx* cx) {
	self.open_sheet = -1;
}

<* Follow the pointer while the left button is held down on the line of the pinned sheet on `side`. *>
fn void Dock.size_pinned(&self, Cx* cx, DockStripe side, PointerEvent event) {
	switch (event.kind) {
		case POINTER_DOWN:
			if (event.button != qbui::LEFT_BUTTON) return cx.skip_render();
			self.pin_sizing = side;
			self.grab = is_row(side) ? event.y : event.x;
			return cx.skip_render();
		case POINTER_UP:
			self.pin_sizing = NONE;
			return cx.skip_render();
		default:
			if (self.pin_sizing != side) return cx.skip_render();
			// the event is from the grip as last laid out; every move before the next layout is measured from there
			float moved = (is_row(side) ? event.y : event.x) - self.grab;
			float size = self.pinned_laid[side.ordinal] + (side == RIGHT || side == BOTTOM ? -moved : moved);
			self.pinned_size[side.ordinal] = pinned_clamp(self, side, size);
	}
}

<* Note whether the pointer is over the grip of the pinned sheet on `side`, whose line shows it. *>
fn void Dock.hover_pinned(&self, Cx* cx, DockStripe side, bool over) {
	if (over) {
		self.pin_hovered = side;
	} else if (self.pin_hovered == side) {
		self.pin_hovered = NONE;
	}
}

<* What a toggle button does: show `panel` if it is not showing, else hide it. *>
fn void Dock.toggle(&self, Cx* cx, int panel) {
	int before = self.active;
	self.set_hidden(panel, self.showing(panel));
	send_if_changed(self, cx, before);
}

<* The index of the panel with `id`, or -1. *>
fn int Dock.find(&self, String id) {
	foreach (i, p : self.panels) if (p.id == id && !closed(p)) return (int)i;
	return -1;
}

<* Show `panel` in its group, sending `changed` when that makes another document active, as the user's choice. *>
fn void Dock.show(&self, Cx* cx, int panel) {
	int before = self.active;
	self.activate(panel);
	send_if_changed(self, cx, before);
}

<* Show `panel` in its group from code, making a document the `active` one; sends nothing. *>
fn void Dock.activate(&self, int panel) => self.set_hidden(panel, false);

<*
 Move `panel` to `group`: among its tabs, or into a new group on `side` of it. A group left without tabs is removed,
 and its split gives the room to the other child.
*>
fn void Dock.move(&self, int panel, int group, DockSide side) {
	int from = self.panels[panel].group;
	if (from == group && (side == MIDDLE || tabs(self, group) == 1)) {
		self.nodes[group].shown = panel;
		return;
	}

	int to = group;
	if (side != MIDDLE) {
		to = new_node(self, { .live = true });
		int split = new_node(
			self,
			{ .live = true, .split = true, .vertical = side == TOP || side == BOTTOM, .share = 0.5 }
		);
		replace(self, group, split);
		bool before = side == LEFT || side == TOP;
		self.nodes[split].first = before ? to : group;
		self.nodes[split].second = before ? group : to;
		self.nodes[to].parent = split;
		self.nodes[group].parent = split;
	}
	self.panels[panel].group = to;
	self.panels[panel].order = ++self.orders;
	self.panels[panel].hidden = false;
	self.nodes[to].shown = panel;
	if (self.panels[panel].document) self.active = panel;

	if (!tabs(self, from)) {
		remove_group(self, from);
	} else if (self.nodes[from].shown == panel) {
		self.nodes[from].shown = first_tab(self, from);
	}
	settle_center(self);
}

<*
 Move a tab dropped on a zone of this dock; tabs of another dock, the center panel, and tabs dropped among the center
 panel's are left where they are.
*>
fn void Dock.drop(&self, Cx* cx, DockZone zone, DockTab tab) {
	if (tab.dock != cx.entity || tab.panel < 0 || tab.panel >= self.panels.len()) return;
	DockPanel* p = &self.panels[tab.panel];
	if (p.center || p.document || (zone.side == MIDDLE && editor_group(self, zone.group))) return;
	int before = self.active;
	self.move(tab.panel, zone.group, zone.side);
	send_if_changed(self, cx, before);
}

<* Move a document whose tab was dropped on a zone of an editor group of this dock; other drops are left. *>
fn void Dock.drop_document(&self, Cx* cx, DockZone zone, DockDocument doc) {
	if (doc.dock != cx.entity || doc.panel < 0 || doc.panel >= self.panels.len()) return;
	DockPanel* p = &self.panels[doc.panel];
	if (!p.document || closed(*p) || !editor_group(self, zone.group)) return;
	int before = self.active;
	self.move(doc.panel, zone.group, zone.side);
	send_if_changed(self, cx, before);
}

<*
 Open a document, such as a file, as the shown tab of `group`: by default the group of the active document, else the
 center panel's, else the first. The dock copies the strings; a document with `id` already open is shown instead.
 Documents are only in editor groups, with the center panel: tool panels do not join them, and they do not join tool
 panels. Returns its index, which stays the same until it is closed.
*>
fn int Dock.open(&self, String id, String title, Icon icon = { }, String detail = "", int group = -1) {
	int panel = self.find(id);
	if (panel >= 0) {
		self.set_hidden(panel, false);
		return panel;
	}

	if (group < 0) group = self.active >= 0 ? self.panels[self.active].group : center_group(self);
	Allocator a = self.panels.allocator;
	DockPanel p = {
		.id = id.copy(a),
		.title = title.copy(a),
		.detail = detail.copy(a),
		.icon = icon,
		.document = true,
		.group = group,
		.order = ++self.orders,
	};
	panel = -1;
	foreach (i, slot : self.panels) {
		if (closed(slot)) {
			panel = (int)i;
			break;
		}
	}
	if (panel < 0) {
		self.panels.push(p);
		panel = (int)self.panels.len() - 1;
	} else {
		self.panels[panel] = p;
	}
	self.nodes[group].shown = panel;
	self.active = panel;
	return panel;
}

<*
 Close the document `panel` and free its strings; tool panels are left. Its group shows the next tab, and a group left
 without documents goes, unless it is the last editor group, which stays and shows the center panel.
*>
fn void Dock.remove(&self, int panel) {
	DockPanel* p = &self.panels[panel];
	if (!p.document || closed(*p)) return;
	int group = p.group;
	free_strings(self, p);
	*p = { .document = true, .group = -1 };

	if (self.nodes[group].shown == panel) self.nodes[group].shown = first_tab(self, group);
	if (!tabs(self, group)) remove_group(self, group);
	settle_center(self);
	if (self.closing == panel) self.closing = -1;
	if (self.menu_panel == panel) self.menu_panel = -1;
	if (self.active == panel) self.active = shown_document(self, group);
}

<*
 Give the document `panel` a new title and detail, copied, as when its file is renamed; a non-empty `id` replaces its
 id too, as when it is saved under another path.
*>
fn void Dock.rename(&self, int panel, String title, String detail = "", String id = "") {
	DockPanel* p = &self.panels[panel];
	if (!p.document || closed(*p)) return;
	Allocator a = self.panels.allocator;
	String new_title = title.copy(a); // before freeing, in case `title` is the old one
	String new_detail = detail.copy(a);
	p.title.free(a);
	p.detail.free(a);
	p.title = new_title;
	p.detail = new_detail;
	if (!id.len) return;
	String new_id = id.copy(a);
	p.id.free(a);
	p.id = new_id;
}

<*
 What a document's close button and a middle click on its tab do: send `close_asked` (`on_close`) with `closing` set
 to `panel`, for the app to ask about unsaved changes and `remove` it; without a handler, remove it at once.
*>
fn void Dock.ask_close(&self, Cx* cx, int panel) {
	if (!self.close_asked.envelope.deliver) {
		int before = self.active;
		self.remove(panel);
		send_if_changed(self, cx, before);
		return;
	}
	self.closing = panel;
	cx.send(self.close_asked);
}

<* What a right click on a document's tab does: make it `menu_panel` and send `menu_asked` (`on_menu`). *>
fn void Dock.ask_menu(&self, Cx* cx, int panel) {
	cx.skip_render();
	self.menu_panel = panel;
	cx.send(self.menu_asked);
}

// Send `changed` when the user's action made another document active than `before`.
fn void send_if_changed(Dock* self, Cx* cx, int before) @private {
	if (self.active != before) cx.send(self.changed);
}

<* Note whether the pointer is over the grip of `split`, whose line shows it. *>
fn void Dock.hover(&self, Cx* cx, int split, bool over) {
	if (over) {
		self.hovered = split;
	} else if (self.hovered == split) {
		self.hovered = -1;
	}
}

<* Follow the pointer while the left button is held down on the splitter of `split`. *>
fn void Dock.size(&self, Cx* cx, int split, PointerEvent event) {
	DockNode* n = &self.nodes[split];
	float at = n.vertical ? event.y : event.x;
	switch (event.kind) {
		case POINTER_DOWN:
			if (event.button != qbui::LEFT_BUTTON) return cx.skip_render();
			self.sizing = split;
			self.grab = at;
			return cx.skip_render();
		case POINTER_UP:
			self.sizing = -1;
			return cx.skip_render();
		default:
			if (self.sizing != split) return cx.skip_render();
			// `at` is from the splitter as last laid out; every move before the next layout is measured from there
			float room = (n.vertical ? n.area.h : n.area.w) - DOCK_LINE;
			if (room <= 0) return cx.skip_render();
			n.share = math::clamp((n.laid + at - self.grab) / room, 0f, 1f);
	}
}

<*
 The layout as JSON: a node is `{"split": "row" or "column", "share": 0.5, "first": node, "second": node}` or
 `{"tabs": [ids], "shown": id, "hidden": [ids], "pinned": [ids]}`. The text is in `allocator`.
*>
fn String Dock.save(&self, Allocator allocator) {
	@pool() {
		DString out;
		out.init(tmem);
		write_node(self, &out, self.root);
		return out.copy_str(allocator);
	};
}

<*
 Read a layout `save` wrote. Ids the dock does not have are dropped, and panels the text does not place go to the
 first group; text that is not such a layout is an error and leaves the layout as it was. The active document stays
 active unless the layout places it in a group that shows another.
*>
fn void? Dock.load(&self, String text) {
	@pool() {
		String before = self.save(tmem);
		int active = self.active;
		Object* layout = json::tparse(text)!;
		if (catch excuse = read_layout(self, layout, active)) {
			read_layout(self, json::tparse(before)!!, active)!!;
			return excuse~;
		}
	};
}

<*
 Lay out the dock `handle` with the style (it grows by default): each group's tabs over its shown panel, whose page
 the body renders from the panel's id, in splits with splitters between them, and the stripes of toggle buttons on
 the sides that panels put theirs on: columns on the left and right, rows on the top and bottom between them. While a
 tab of the dock is dragged, every group shows drop zones, and
 `look.preview` over the part of the group a drop on the zone under the pointer gives the tab.
 `headless::@dock(cx, self.dock, look ; String id) { if (id == "files") cx.view(self.files); ... };`
*>
macro void @dock(Cx* cx, entity::Handle{Dock} handle, DockLook look, Style style = { .grow = 1 }; @body(String id)) {
	Dock* d = handle.get(cx)!!; // read, so that changes lay the dock out again
	bool dragging = cx.dragging(DockTab);
	bool dragging_document = cx.dragging(DockDocument);
	List{DockStep} steps;
	steps.init(cx.elements);
	int root = collapse(d, d.root);
	if (visible(d, root)) steps.push({ .node = root, .parent = -1 });
	style.flex = ROW;
	Style strip = look.strip;
	strip.flex = ROW;
	// stripes on the top or bottom put a column between the side stripes, and one between the side sheets
	bool rows = has_stripe(d, TOP) || has_stripe(d, BOTTOM);
	cx.@div(style) {
		stripe(cx, handle, d, &look, LEFT);
		if (rows) cx.open({ .flex = COLUMN, .grow = 1 }, $$FILE, $$LINE);
		stripe(cx, handle, d, &look, TOP);
		// in the column, a set height of 1 that grows: the panes get the room the stripes leave, not their content's
		// height, which the pinned rows would otherwise push past the window on every drag
		cx.@div({ .flex = ROW, .grow = 1, .h = rows ? 1 : 0, .clip = true, .measure = &d.panes }) {
			@pinned(cx, handle, d, &look, LEFT ; String id) {
				@body(id);
			};
			if (rows) {
				cx.open({ .flex = COLUMN, .grow = 1, .clip = true }, $$FILE, $$LINE);
				@pinned(cx, handle, d, &look, TOP ; String id) {
					@body(id);
				};
			}
			while (try step = steps.pop()) {
				DockNode* n = &d.nodes[step.node];
				if (step.close) {
					grip(cx, handle, &look, step.node, n);
					cx.close();
					continue;
				}
				if (step.splitter) {
					Style line = look.splitter;
					bool active = d.hovered == step.node || d.sizing == step.node;
					if (active && line.hover.bg.a) line.bg = line.hover.bg;
					if (n.vertical) {
						line.h = DOCK_LINE;
					} else {
						line.w = DOCK_LINE;
					}
					cx.box(line);
					continue;
				}
				Style node = node_style(d, step.node, step.parent);
				if (rows && step.node == root) node.h = 1; // between the pinned rows, the room they leave
				cx.open(node, $$FILE, $$LINE);
				if (n.split) {
					steps.push({ .node = step.node, .close = true });
					steps.push({ .node = collapse(d, n.second), .parent = step.node });
					steps.push({ .node = step.node, .splitter = true });
					steps.push({ .node = collapse(d, n.first), .parent = step.node });
					continue;
				}
				int[] tabs = strip_tabs(d, step.node, cx.elements);
				bool editor = editor_group(d, step.node);
				if (has_documents(d, step.node)) {
					document_strip(cx, handle, d, &look, step.node, tabs);
					if (look.rule.h) cx.box(look.rule);
				} else if (tabs.len > 1 || !d.panels[tabs[0]].center) {
					cx.@div(strip) {
						foreach (int i : tabs) {
							bool shown = i == n.shown;
							Style marker = look.marker;
							if (!shown) marker.bg = { };
							On drag; // the center panel stays where it is
							if (!d.panels[i].center) drag = cx.drag((DockTab) { handle.index, i });
							cx.@div(shown ? look.shown_tab : look.tab, cx.on_click(handle, &Dock.show, i), drag) {
								if (marker.h) cx.box(marker);
								cx.@div(look.label) {
									Icon icon = d.panels[i].icon;
									if (!icon.is_empty()) cx.icon(icon, look.icon);
									cx.text(d.panels[i].title, shown ? look.shown_title : look.title);
								};
							};
							if (look.divider.w) cx.box(look.divider);
						}
					};
					if (look.rule.h) cx.box(look.rule);
				}
				cx.@div({ .flex = COLUMN, .grow = 1, .clip = true }) {
					@body(d.panels[n.shown].id);
				};
				if (dragging) zones(cx, handle, &look, step.node, n.area, !editor, false);
				if (dragging_document && editor) zones(cx, handle, &look, step.node, n.area, true, true);
				cx.close();
			}
			if (rows) {
				@pinned(cx, handle, d, &look, BOTTOM ; String id) {
					@body(id);
				};
				pinned_grip(cx, handle, d, &look, TOP);
				pinned_grip(cx, handle, d, &look, BOTTOM);
				cx.close();
			}
			@pinned(cx, handle, d, &look, RIGHT ; String id) {
				@body(id);
			};
			pinned_grip(cx, handle, d, &look, LEFT);
			pinned_grip(cx, handle, d, &look, RIGHT);
			if (d.open_sheet >= 0) {
				@sheet(cx, handle, d, &look, d.open_sheet ; String id) {
					@body(id);
				};
			}
		};
		stripe(cx, handle, d, &look, BOTTOM);
		if (rows) cx.close();
		stripe(cx, handle, d, &look, RIGHT);
	};
}

// The sheet pinned and showing on `side`, if there is one.
macro void @pinned(
	Cx* cx,
	entity::Handle{Dock} handle,
	Dock* d,
	DockLook* look,
	DockStripe side; @body(String id)
) @private {
	int panel = d.pinned_shown[side.ordinal];
	if (panel >= 0) {
		@sheet(cx, handle, d, look, panel ; String id) {
			@body(id);
		};
	}
}

// Whether `side` is the top or the bottom, whose stripe is a row and whose sheets are as wide as the panes.
fn bool is_row(DockStripe side) @private => side == TOP || side == BOTTOM;

// Whether a panel has its toggle button in the stripe on `side`.
fn bool has_stripe(Dock* d, DockStripe side) @private {
	foreach (p : d.panels) if (p.stripe == side) return true;
	return false;
}

// `size` of the pinned sheet on `side`, leaving the panes beside it at least DOCK_MIN once their room is known.
fn float pinned_clamp(Dock* d, DockStripe side, float size) @private {
	float most = (is_row(side) ? d.panes.h : d.panes.w) - DOCK_LINE - DOCK_MIN; // the line takes room too
	return most > DOCK_MIN ? math::clamp(size, DOCK_MIN, most) : math::max(size, DOCK_MIN);
}

// The grip over the line of the pinned sheet on `side`, if one shows, last in the panes (in the column between the
// side sheets for the top and bottom) so that nothing is drawn over it.
fn void pinned_grip(Cx* cx, entity::Handle{Dock} handle, Dock* d, DockLook* look, DockStripe side) @private {
	if (d.pinned_shown[side.ordinal] < 0) return;
	bool row = is_row(side);
	float room = row ? d.panes.h : d.panes.w;
	float laid = d.pinned_laid[side.ordinal];
	float line = side == LEFT || side == TOP ? laid : room - laid - DOCK_LINE; // from the panes' left or top edge
	float at = line - (SPLITTER - DOCK_LINE) / 2 - room;
	Style grip = look.grip;
	grip.overlay = true; // it takes no room: it starts at its parent's end, and moves back over the line
	if (row) {
		grip.h = SPLITTER;
		grip.y = at;
	} else {
		grip.w = SPLITTER;
		grip.x = at;
	}
	if (grip.cursor == DEFAULT) grip.cursor = row ? NS_RESIZE : EW_RESIZE;
	cx.box(
		grip,
		cx.on_pointer_down(handle, &Dock.size_pinned, side),
		cx.on_pointer_move(handle, &Dock.size_pinned, side),
		cx.on_pointer_up(handle, &Dock.size_pinned, side),
		cx.on_hover(handle, &Dock.hover_pinned, side)
	);
}

// The sheet `panel`: floating over the panes from its side, or pinned there as a column (a row on the top or bottom)
// apart from them by a line; its header has its icon, title and pin button over the page the body renders.
macro void @sheet(Cx* cx, entity::Handle{Dock} handle, Dock* d, DockLook* look, int panel; @body(String id)) @private {
	DockPanel* p = &d.panels[panel];
	bool row = is_row(p.stripe);
	Style column = p.pinned ? look.pinned : look.sheet;
	column.flex = COLUMN;
	On escape = cx.on_key("escape", handle, &Dock.close_sheet);
	if (!p.pinned) {
		// anchored to a sliver at its left or top edge, so that it ends at the panes' edge on its side
		Popup at;
		if (row) {
			column.w = d.panes.w;
			float y = p.stripe == BOTTOM ? d.panes.h - column.h - 1 : -1;
			at = { .y = y, .h = 1, .side = BELOW };
		} else {
			column.h = d.panes.h;
			float x = p.stripe == RIGHT ? d.panes.w - column.w - 1 : -1;
			at = { .x = x, .w = 1, .h = d.panes.h, .side = RIGHT };
		}
		cx.@popup(at, column, escape) {
			@sheet_page(cx, handle, d, look, panel ; String id) {
				@body(id);
			};
		};
		return;
	}

	float size = pinned_clamp(d, p.stripe, d.pinned_size[p.stripe.ordinal] ?: (row ? column.h : column.w));
	d.pinned_laid[p.stripe.ordinal] = size;
	Style line = look.splitter;
	// a set size the panes beside it do not squeeze; across, it stretches with them
	if (row) {
		column.w = 0;
		column.h = size;
		column.min_h = size;
		line.h = DOCK_LINE;
	} else {
		column.h = 0;
		column.w = size;
		column.min_w = size;
		line.w = DOCK_LINE;
	}
	bool active = d.pin_hovered == p.stripe || d.pin_sizing == p.stripe;
	if (active && line.hover.bg.a) line.bg = line.hover.bg;
	line.hover = { };
	bool after = p.stripe == RIGHT || p.stripe == BOTTOM; // after the panes, with the line between
	if (after) cx.box(line);
	cx.@div(column, escape) {
		@sheet_page(cx, handle, d, look, panel ; String id) {
			@body(id);
		};
	};
	if (!after) cx.box(line);
}

// What a sheet holds: its header with the icon, title and pin button, then its page.
macro void @sheet_page(
	Cx* cx,
	entity::Handle{Dock} handle,
	Dock* d,
	DockLook* look,
	int panel; @body(String id)
) @private {
	DockPanel* p = &d.panels[panel];
	cx.@div(look.sheet_header) {
		if (!p.icon.is_empty()) cx.icon(p.icon, look.icon);
		cx.text(p.title, look.shown_title);
		cx.box({ .grow = 1 });
		On on = p.pinned ? cx.on_click(handle, &Dock.unpin, panel) : cx.on_click(handle, &Dock.pin, panel);
		cx.@div(look.pin_button, on) {
			cx.icon(p.pinned ? look.unpin : look.pin, { .w = look.icon.w });
		};
	};
	if (look.rule.h) cx.box(look.rule);
	cx.@div({ .flex = COLUMN, .grow = 1, .clip = true }) {
		@body(p.id);
	};
}

// One step of laying out a dock's tree without recursion: a node, the splitter of a split, or closing a split.
struct DockStep @private {
	int node;
	int parent; // the split laid out around the node; -1 = none, as for the root or a node whose sibling is hidden
	bool splitter; // the line between a split's children
	bool close; // the end of a split, with the grip over its line
}

// The grip of `split`, last in it, so that no pane is drawn over it or takes its presses.
fn void grip(Cx* cx, entity::Handle{Dock} handle, DockLook* look, int split, DockNode* n) @private {
	Style grip = look.grip;
	grip.overlay = true; // it takes no room: it starts at the split's end, and moves back over the line
	float back = (n.vertical ? n.area.h : n.area.w) - n.laid + (SPLITTER - DOCK_LINE) / 2;
	if (n.vertical) {
		grip.h = SPLITTER;
		grip.y = -back;
	} else {
		grip.w = SPLITTER;
		grip.x = -back;
	}
	if (grip.cursor == DEFAULT) grip.cursor = n.vertical ? NS_RESIZE : EW_RESIZE;
	cx.box(
		grip,
		cx.on_pointer_down(handle, &Dock.size, split),
		cx.on_pointer_move(handle, &Dock.size, split),
		cx.on_pointer_up(handle, &Dock.size, split),
		cx.on_hover(handle, &Dock.hover, split)
	);
}

// The toggle buttons of the panels whose stripe is `side`, in the order they were added; nothing when there are none.
fn void stripe(Cx* cx, entity::Handle{Dock} handle, Dock* d, DockLook* look, DockStripe side) @private {
	if (!has_stripe(d, side)) return;

	bool row = is_row(side);
	Style column = look.stripe;
	Style line = look.splitter;
	line.hover = { };
	if (row) {
		column.flex = ROW;
		@swap(column.px, column.py);
		line.h = DOCK_LINE;
	} else {
		column.flex = COLUMN;
		line.w = DOCK_LINE;
	}
	bool after = side == RIGHT || side == BOTTOM; // after the panes, with the line between
	if (after) cx.box(line);
	cx.@div(column) {
		foreach (int i, p : d.panels) {
			if (p.stripe != side) continue;
			@tooltip_area(cx, p.title, d.showing(i) ? look.shown_toggle : look.toggle ; bool tip) {
				cx.attach(cx.on_click(handle, &Dock.toggle, i));
				if (p.icon.is_empty()) {
					cx.text(p.title, look.toggle_icon);
				} else {
					cx.icon(p.icon, look.toggle_icon);
				}
				if (tip) {
					// beside the button, or on its left at the window's right edge; for a row under it, or over it at
					// the window's bottom edge, where a stripe on the bottom is
					cx.@popup({ .side = row ? BELOW : RIGHT, .gap = 6 }, look.tip) {
						cx.text(p.title, look.tip_text);
					};
				}
			};
		}
	};
	if (!after) cx.box(line);
}

// The style of the element of `node`, laid out in `parent` (-1 = alone): a split's first child has its share of the
// room, the second the rest. Before the split's first layout, the room is not known yet, and the children grow by
// their shares.
fn Style node_style(Dock* d, int node, int parent) @private {
	DockNode* n = &d.nodes[node];
	Style s = { .flex = n.split ? (n.vertical ? COLUMN : ROW) : COLUMN, .clip = true, .measure = &n.area };
	if (parent < 0) {
		s.grow = 1;
		return s;
	}

	DockNode* p = &d.nodes[parent];
	bool first = collapse(d, p.first) == node;
	float room = (p.vertical ? p.area.h : p.area.w) - DOCK_LINE;
	if (room <= 0) {
		s.grow = first ? p.share : 1 - p.share;
		return s;
	}
	if (!first) {
		s.grow = 1;
		return s;
	}
	float size = room > 2 * DOCK_MIN ? math::clamp(p.share * room, DOCK_MIN, room - DOCK_MIN) : p.share * room;
	p.laid = size;
	if (p.vertical) {
		s.h = size;
	} else {
		s.w = size;
	}
	return s;
}

// Whether `node` shows anything: a group with a panel that is not hidden, or a split with such a group.
fn bool visible(Dock* d, int node) @private {
	DockNode* n = &d.nodes[node];
	if (n.split) return visible(d, n.first) || visible(d, n.second);
	foreach (p : d.panels) if (p.group == node && laid(p)) return true;
	return false;
}

// `node`, or what is laid out in its place: the child of a split whose other child shows nothing, and so on down.
fn int collapse(Dock* d, int node) @private {
	while (d.nodes[node].split) {
		DockNode* n = &d.nodes[node];
		if (!visible(d, n.first)) {
			node = n.second;
		} else if (!visible(d, n.second)) {
			node = n.first;
		} else {
			break;
		}
	}
	return node;
}

// Whether `group` holds the center panel.
fn bool has_center(Dock* d, int group) @private {
	foreach (p : d.panels) if (p.group == group && p.center) return true;
	return false;
}

// Whether `group` holds a document.
fn bool has_documents(Dock* d, int group) @private {
	foreach (p : d.panels) if (p.group == group && p.document) return true;
	return false;
}

// Whether `group` is an editor group, of documents and the center panel, which tool panels do not join.
fn bool editor_group(Dock* d, int group) @private => has_center(d, group) || has_documents(d, group);

// Whether `p` is a closed document, a free slot for the next one.
fn bool closed(DockPanel p) @private => p.document && !p.id.len;

// The center panel, or -1.
fn int center_panel(Dock* d) @private {
	foreach (i, p : d.panels) if (p.center) return (int)i;
	return -1;
}

// The group of the center panel, else the first group.
fn int center_group(Dock* d) @private {
	int center = center_panel(d);
	return center >= 0 ? d.panels[center].group : first_group(d, d.root);
}

// The shown document of `group`, else of the first group that shows one, or -1.
fn int shown_document(Dock* d, int group) @private {
	DockNode* n = &d.nodes[group];
	if (n.live && n.shown >= 0 && d.panels[n.shown].document) return n.shown;
	foreach (node : d.nodes) {
		if (node.live && !node.split && node.shown >= 0 && d.panels[node.shown].document) return node.shown;
	}
	return -1;
}

// Keep the center panel with documents: when its group has none left and another group has, it moves there and its
// emptied group goes, so only the last editor group stays empty, showing the center panel.
fn void settle_center(Dock* d) @private {
	int center = center_panel(d);
	if (center < 0) return;
	int group = d.panels[center].group;
	if (has_documents(d, group)) return;
	foreach (p : d.panels) {
		if (!p.document || p.group < 0) continue;
		d.panels[center].group = p.group;
		d.panels[center].order = ++d.orders;
		if (!tabs(d, group)) {
			remove_group(d, group);
		} else if (d.nodes[group].shown == center) {
			d.nodes[group].shown = first_tab(d, group);
		}
		return;
	}
}

// Free the dock's copies of the strings of the document `p`.
fn void free_strings(Dock* d, DockPanel* p) @private {
	Allocator a = d.panels.allocator;
	p.id.free(a);
	p.title.free(a);
	p.detail.free(a);
}

// The panels on the strip of `group` in tab order, in `allocator`: those that take room, but the center panel in an
// editor group with documents, where it has no tab.
fn int[] strip_tabs(Dock* d, int group, Allocator allocator) @private {
	int[] tabs = sorted_tabs(d, group, allocator, false);
	if (!has_documents(d, group)) return tabs;
	usz n;
	foreach (panel : tabs) {
		if (!d.panels[panel].center) tabs[n++] = panel;
	}
	return tabs[:n];
}

// The strip of the editor group `group`, with the documents' tabs `tabs`, which scrolls sideways: each tab with its
// icon, modified dot, title, detail and close button, and closed by a middle click as well.
fn void document_strip(Cx* cx, entity::Handle{Dock} handle, Dock* d, DockLook* look, int group, int[] tabs) @private {
	DockNode* n = &d.nodes[group];
	Style strip = look.document_strip;
	strip.flex = ROW;
	strip.scroll = &n.scroll;
	// Left and Right on a focused tab show the one before or after the shown one, wrapping around, as `@tab` does
	usz at;
	foreach (usz i, panel : tabs) {
		if (panel == n.shown) at = i;
	}
	int before = tabs[at ? at - 1 : tabs.len - 1];
	int after = tabs[at + 1 < tabs.len ? at + 1 : 0];
	cx.@div(strip) {
		foreach (int panel : tabs) {
			DockPanel* p = &d.panels[panel];
			bool shown = panel == n.shown;
			Style tab = shown ? look.shown_tab : look.tab;
			tab.focusable = true;
			cx.@div(
				tab,
				cx.on_click(handle, &Dock.show, panel),
				cx.on_key("left", handle, &Dock.show, before),
				cx.on_key("right", handle, &Dock.show, after),
				cx.on_middle_click(handle, &Dock.ask_close, panel),
				cx.on_right_click(handle, &Dock.ask_menu, panel),
				cx.drag((DockDocument) { handle.index, panel })
			) {
				Style marker = look.marker;
				if (!shown) marker.bg = { };
				if (marker.h) cx.box(marker);
				cx.@div(look.tab_strip.label) {
					if (!p.icon.is_empty()) cx.icon(p.icon, look.icon);
					if (p.modified) cx.box(look.modified);
					cx.text(p.title, shown ? look.shown_title : look.title);
					if (p.detail.len) cx.text(p.detail, look.detail);
					cx.@div(look.close_button, cx.on_click(handle, &Dock.ask_close, panel)) {
						cx.icon(look.close, look.close_icon);
					};
				};
			};
			if (look.divider.w) cx.box(look.divider);
		}
	};
}

// The drop zones over a group `area` in size, the middle unless `middle` is off and a quarter along each side, under
// them the preview of the zone under the pointer; with `document`, for a dragged document's tab.
fn void zones(
	Cx* cx,
	entity::Handle{Dock} handle,
	DockLook* look,
	int group,
	Measure area,
	bool middle,
	bool document
) @private {
	float w = area.w;
	float h = area.h;
	float[4][5] zones = {
		{ w / 4, h / 4, w / 2, h / 2 },
		{ 0, 0, w / 4, h },
		{ w * 3 / 4, 0, w / 4, h },
		{ w / 4, 0, w / 2, h / 4 },
		{ w / 4, h * 3 / 4, w / 2, h / 4 },
	};
	float[4][5] previews = {
		{ 0, 0, w, h },
		{ 0, 0, w / 2, h },
		{ w / 2, 0, w / 2, h },
		{ 0, 0, w, h / 2 },
		{ 0, h / 2, w, h / 2 },
	};

	cx.box({ .overlay = true }); // the preview, styled once the zone under the pointer is known
	Element* preview = cx.parent.last_child;
	foreach (side, r : zones) {
		if (side == 0 && !middle) continue; // tool panels do not join an editor group
		DockZone zone = { group, DockSide::from_ordinal(side) };
		On drop = document ? cx.on_drop(handle, &Dock.drop_document, zone) : cx.on_drop(handle, &Dock.drop, zone);
		cx.box(placed(look.zone, r, h), drop);
		if (cx.drop_target()) preview.style = placed(look.preview, previews[side], h);
	}
}

// `style` over the rect `r` (x, y, w, h) of a group `h` high, after its tabs and page.
fn Style placed(Style style, float[4] r, float h) @private {
	style.overlay = true;
	style.x = r[0];
	style.y = r[1] - h; // the group's tabs and page come before, so this starts at its bottom
	style.w = r[2];
	style.h = r[3];
	return style;
}

// Whether `p` takes room in its group: neither hidden nor a sheet.
fn bool laid(DockPanel p) @private => !p.hidden && !p.sheet;

// Whether `p` takes room and has a tab of its own among others: not the center panel.
fn bool tabbed(DockPanel p) @private => laid(p) && !p.center;

// The panels of `group` in tab order, those hidden or floating as sheets too with `hidden`, in `allocator`.
fn int[] sorted_tabs(Dock* d, int group, Allocator allocator, bool hidden = true) @private {
	List{int} out;
	out.init(allocator);
	foreach (i, p : d.panels) if (p.group == group && (hidden || laid(p))) out.push((int)i);
	int[] tabs = out.array_view();
	// insertion sort: a group has a handful of tabs
	for (usz i = 1; i < tabs.len; i++) {
		for (usz j = i; j > 0 && d.panels[tabs[j]].order < d.panels[tabs[j - 1]].order; j--) {
			@swap(tabs[j], tabs[j - 1]);
		}
	}
	return tabs;
}

// How many panels `group` has.
fn int tabs(Dock* d, int group) @private {
	int n;
	foreach (p : d.panels) if (p.group == group) n++;
	return n;
}

// The first panel of `group` in tab order that takes room in it and has a tab, else the first other one, or -1.
fn int first_tab(Dock* d, int group) @private {
	int first = -1;
	foreach (i, p : d.panels) {
		if (p.group != group) continue;
		if (first < 0) {
			first = (int)i;
			continue;
		}
		DockPanel* f = &d.panels[first];
		if (tabbed(*f) != tabbed(p) ? tabbed(p) : p.order < f.order) first = (int)i;
	}
	return first;
}

// The top-left group under `node`.
fn int first_group(Dock* d, int node) @private {
	while (d.nodes[node].split) node = d.nodes[node].first;
	return node;
}

// Add `n`, in a dead slot if there is one; returns its index.
fn int new_node(Dock* d, DockNode n) @private {
	foreach (i, &slot : d.nodes) {
		if (!slot.live) {
			*slot = n;
			return (int)i;
		}
	}
	d.nodes.push(n);
	return (int)d.nodes.len() - 1;
}

// Put `with` where `node` is in the tree, with `node`'s parent.
fn void replace(Dock* d, int node, int with) @private {
	int parent = d.nodes[node].parent;
	d.nodes[with].parent = parent;
	if (parent < 0) {
		d.root = with;
	} else if (d.nodes[parent].first == node) {
		d.nodes[parent].first = with;
	} else {
		d.nodes[parent].second = with;
	}
}

// Remove the empty `group`; its parent split gives its place to the other child.
fn void remove_group(Dock* d, int group) @private {
	int split = d.nodes[group].parent;
	if (split < 0) return; // the last group stays
	int other = d.nodes[split].first == group ? d.nodes[split].second : d.nodes[split].first;
	replace(d, split, other);
	d.nodes[group].live = false;
	d.nodes[split].live = false;
	if (d.sizing == split) d.sizing = -1;
	if (d.hovered == split) d.hovered = -1;
}

fn void write_node(Dock* d, DString* out, int node) @private {
	DockNode* n = &d.nodes[node];
	if (n.split) {
		out.appendf(`{"split": "%s", "share": %g, "first": `, n.vertical ? "column" : "row", n.share);
		write_node(d, out, n.first);
		out.append_string(`, "second": `);
		write_node(d, out, n.second);
		out.append_char('}');
		return;
	}
	out.append_string(`{"tabs": [`);
	foreach (i, panel : sorted_tabs(d, node, tmem)) {
		if (i) out.append_string(", ");
		write_string(out, d.panels[panel].id);
	}
	out.append_string(`], "shown": `);
	write_string(out, n.shown >= 0 ? d.panels[n.shown].id : "");
	out.append_string(`, "hidden": [`);
	write_ids(d, out, node, false);
	out.append_string(`], "pinned": [`);
	write_ids(d, out, node, true);
	out.append_string("]}");
}

// The ids of the panels of `group` that are pinned sheets, or else of those hidden.
fn void write_ids(Dock* d, DString* out, int group, bool pinned) @private {
	bool listed;
	foreach (panel : sorted_tabs(d, group, tmem)) {
		DockPanel* p = &d.panels[panel];
		if (pinned ? !p.pinned : !p.hidden) continue;
		if (listed) out.append_string(", ");
		write_string(out, p.id);
		listed = true;
	}
}

fn void write_string(DString* out, String s) @private {
	out.append_char('"');
	foreach (c : s) {
		if (c == '"' || c == '\\') out.append_char('\\');
		out.append_char(c);
	}
	out.append_char('"');
}

// Replace the tree with the one `layout` describes, keeping document `active` active unless the layout shows another
// in its group.
fn void? read_layout(Dock* d, Object* layout, int active) @private {
	d.nodes.clear();
	d.sizing = -1;
	d.hovered = -1;
	d.open_sheet = -1;
	d.pinned_shown = { -1, -1, -1, -1, -1 };
	d.active = -1;
	d.closing = -1;
	d.menu_panel = -1;
	foreach (&p : d.panels) {
		if (closed(*p)) continue;
		p.group = -1;
		p.hidden = false;
		p.pinned = false;
	}
	int root = read_node(d, layout, -1)!;
	if (root < 0) root = new_node(d, { .live = true, .parent = -1 });
	d.root = root;
	bool keep = active >= 0 && !closed(d.panels[active]);
	if (keep && d.panels[active].group >= 0) keep = d.nodes[d.panels[active].group].shown == active;

	// panels the text does not place: documents with the center panel, the rest in the first group
	int first = first_group(d, root);
	int center = center_panel(d);
	if (center >= 0 && d.panels[center].group < 0) place(d, center, first);
	int home = center >= 0 ? d.panels[center].group : first;
	foreach (i, p : d.panels) {
		if (p.group < 0 && !p.document) place(d, (int)i, first);
	}
	foreach (i, p : d.panels) {
		if (p.group < 0 && p.document && !closed(p)) place(d, (int)i, home);
	}
	settle_center(d);
	d.active = shown_document(d, home);
	if (keep) d.activate(active);
}

// Put `panel`, which the layout did not place, last in `group`; it is shown when it is the group's first tab, or a
// document where the center panel shows.
fn void place(Dock* d, int panel, int group) @private {
	d.panels[panel].group = group;
	d.panels[panel].order = ++d.orders;
	int shown = d.nodes[group].shown;
	if (tabs(d, group) == 1 || (shown >= 0 && d.panels[shown].center && d.panels[panel].document)) {
		d.nodes[group].shown = panel;
	}
}

// The node `o` describes under `parent`, or -1 when it places none of the dock's panels.
fn int? read_node(Dock* d, Object* o, int parent) @private {
	if (!o.is_map()) return NOT_A_DOCK_LAYOUT~;
	if (try kind = o.get_string("split")) {
		if (kind != "row" && kind != "column") return NOT_A_DOCK_LAYOUT~;
		int split = new_node(d, { .live = true, .split = true, .vertical = kind == "column", .parent = parent });
		d.nodes[split].share = math::clamp((float)o.get_float("share")!, 0f, 1f);
		int first = read_node(d, o.get("first")!, split)!;
		int second = read_node(d, o.get("second")!, split)!;
		if (first >= 0 && second >= 0) {
			d.nodes[split].first = first;
			d.nodes[split].second = second;
			return split;
		}
		d.nodes[split].live = false;
		int only = first >= 0 ? first : second;
		if (only >= 0) d.nodes[only].parent = parent;
		return only;
	}

	Object* tabs = o.get("tabs")!;
	if (!tabs.is_array()) return NOT_A_DOCK_LAYOUT~;
	int group = new_node(d, { .live = true, .parent = parent, .shown = -1 });
	String shown = o.get_string("shown") ?? "";
	for (sz i = 0; i < tabs.get_len(); i++) {
		int panel = d.find(tabs.get_string_at(i)!);
		if (panel < 0 || d.panels[panel].group >= 0) continue;
		d.panels[panel].group = group;
		d.panels[panel].order = ++d.orders;
		if (d.nodes[group].shown < 0 || d.panels[panel].id == shown) d.nodes[group].shown = panel;
	}
	if (d.nodes[group].shown < 0) {
		d.nodes[group].live = false;
		return -1;
	}
	if (try pinned = o.get("pinned")) {
		if (!pinned.is_array()) return NOT_A_DOCK_LAYOUT~;
		for (sz i = 0; i < pinned.get_len(); i++) {
			int panel = d.find(pinned.get_string_at(i)!);
			if (panel >= 0 && d.panels[panel].group == group && d.panels[panel].sheet) d.pin(null, panel);
		}
	}
	if (d.panels[d.nodes[group].shown].sheet) d.nodes[group].shown = first_tab(d, group);
	if (try hidden = o.get("hidden")) {
		if (!hidden.is_array()) return NOT_A_DOCK_LAYOUT~;
		for (sz i = 0; i < hidden.get_len(); i++) {
			int panel = d.find(hidden.get_string_at(i)!);
			if (panel >= 0 && d.panels[panel].group == group) d.set_hidden(panel, true);
		}
	}
	return group;
}
