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

<* A panel of a dock: its stable id, the title on its tab, and the group it is in. *>
struct DockPanel {
	String id; // kept, not copied
	String title; // kept, not copied
	Icon icon; // before the title; zero = none
	int group; // the node of its group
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
}

<* The value a dragged tab carries. *>
struct DockTab {
	uint dock; // the entity of the dock the tab is in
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
}

<* How `@dock` draws a dock: styles of its parts. *>
struct DockLook {
	Style strip; // the row of a group's tabs
	Style tab; // a tab that is not shown
	Style shown_tab; // the tab of the shown panel
	Style title; // the text of a tab
	Style icon; // a tab's icon, before its title
	Style splitter; // the line between a split's children, `DOCK_LINE` thick; `.hover.bg` while its grip is hovered or dragged
	Style grip; // over the line, `SPLITTER` thick, where the pointer takes it
	Style zone; // a drop zone while a tab is dragged
	Style preview; // where a tab dropped on the zone under the pointer goes: the whole group, or a half of it
}

<* An empty dock with one group, whose lists are in `allocator`; free it with `free`. *>
fn Dock dock(Allocator allocator = mem) {
	Dock d = { .sizing = -1, .hovered = -1 };
	d.panels.init(allocator);
	d.nodes.init(allocator);
	d.nodes.push({ .live = true, .parent = -1 });
	return d;
}

<* Free the dock's lists; the ids and titles are the caller's. *>
fn void Dock.free(&self) {
	self.panels.free();
	self.nodes.free();
}

<*
 Register a panel, as the last tab of the first group, with `icon` before its title if it has one; returns its index.
 The strings are kept, not copied.
*>
fn int Dock.add(&self, String id, String title, Icon icon = { }) {
	int group = first_group(self, self.root);
	self.panels.push({ .id = id, .title = title, .icon = icon, .group = group, .order = ++self.orders });
	int panel = (int)self.panels.len() - 1;
	if (tabs(self, group) == 1) self.nodes[group].shown = panel;
	return panel;
}

<* The index of the panel with `id`, or -1. *>
fn int Dock.find(&self, String id) {
	foreach (i, p : self.panels) if (p.id == id) return (int)i;
	return -1;
}

<* Show `panel` in its group. *>
fn void Dock.show(&self, Cx* cx, int panel) {
	self.nodes[self.panels[panel].group].shown = panel;
}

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
	self.nodes[to].shown = panel;

	if (!tabs(self, from)) {
		remove_group(self, from);
	} else if (self.nodes[from].shown == panel) {
		self.nodes[from].shown = first_tab(self, from);
	}
}

<* Move a tab dropped on a zone of this dock; tabs of another dock are left where they are. *>
fn void Dock.drop(&self, Cx* cx, DockZone zone, DockTab tab) {
	if (tab.dock != cx.entity || tab.panel < 0 || tab.panel >= self.panels.len()) return;
	self.move(tab.panel, zone.group, zone.side);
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
 `{"tabs": [ids], "shown": id}`. The text is in `allocator`.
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
 first group; text that is not such a layout is an error and leaves the layout as it was.
*>
fn void? Dock.load(&self, String text) {
	@pool() {
		String before = self.save(tmem);
		Object* layout = json::tparse(text)!;
		if (catch excuse = read_layout(self, layout)) {
			read_layout(self, json::tparse(before)!!)!!;
			return excuse~;
		}
	};
}

<*
 Lay out the dock `handle` with the style (it grows by default): each group's tabs over its shown panel, whose page
 the body renders from the panel's id, in splits with splitters between them. While a tab of the dock is dragged,
 every group shows five drop zones, and `look.preview` over the part of the group a drop on the zone under the
 pointer gives the tab.
 `headless::@dock(cx, self.dock, look ; String id) { if (id == "files") cx.view(self.files); ... };`
*>
macro void @dock(Cx* cx, entity::Handle{Dock} handle, DockLook look, Style style = { .grow = 1 }; @body(String id)) {
	Dock* d = handle.get(cx)!!; // read, so that changes lay the dock out again
	bool dragging = cx.dragging(DockTab);
	List{DockStep} steps;
	steps.init(cx.elements);
	steps.push({ .node = d.root });
	style.flex = ROW;
	Style strip = look.strip;
	strip.flex = ROW;
	cx.@div(style) {
		while (try step = steps.pop()) {
			DockNode* n = &d.nodes[step.node];
			if (step.close) {
				// the grip comes last in the split, so that no pane is drawn over it or takes its presses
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
					cx.on_pointer_down(handle, &Dock.size, step.node),
					cx.on_pointer_move(handle, &Dock.size, step.node),
					cx.on_pointer_up(handle, &Dock.size, step.node),
					cx.on_hover(handle, &Dock.hover, step.node)
				);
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
			cx.open(node_style(d, step.node), $$FILE, $$LINE);
			if (n.split) {
				steps.push({ .node = step.node, .close = true });
				steps.push({ .node = n.second });
				steps.push({ .node = step.node, .splitter = true });
				steps.push({ .node = n.first });
				continue;
			}
			cx.@div(strip) {
				foreach (int i : sorted_tabs(d, step.node, cx.elements)) {
					bool shown = i == n.shown;
					cx.@div(
						shown ? look.shown_tab : look.tab,
						cx.on_click(handle, &Dock.show, i),
						cx.drag((DockTab) { handle.index, i })
					) {
						Icon icon = d.panels[i].icon;
						if (!icon.is_empty()) cx.icon(icon, look.icon);
						cx.text(d.panels[i].title, look.title);
					};
				}
			};
			cx.@div({ .flex = COLUMN, .grow = 1, .clip = true }) {
				@body(d.panels[n.shown].id);
			};
			if (dragging) zones(cx, handle, &look, step.node, n.area);
			cx.close();
		}
	};
}

// One step of laying out a dock's tree without recursion: a node, the splitter of a split, or closing a split.
struct DockStep @private {
	int node;
	bool splitter; // the line between a split's children
	bool close; // the end of a split, with the grip over its line
}

// The style of the element of `node`: a split's first child has its share of the room, the second the rest. Before
// the split's first layout, the room is not known yet, and the children grow by their shares.
fn Style node_style(Dock* d, int node) @private {
	DockNode* n = &d.nodes[node];
	Style s = { .flex = n.split ? (n.vertical ? COLUMN : ROW) : COLUMN, .clip = true, .measure = &n.area };
	if (n.parent < 0) {
		s.grow = 1;
		return s;
	}

	DockNode* p = &d.nodes[n.parent];
	bool first = p.first == node;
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

// The five drop zones over a group `area` in size, the middle and a quarter along each side, under them the preview
// of the zone under the pointer.
fn void zones(Cx* cx, entity::Handle{Dock} handle, DockLook* look, int group, Measure area) @private {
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
		cx.box(
			placed(look.zone, r, h),
			cx.on_drop(handle, &Dock.drop, (DockZone) { group, DockSide::from_ordinal(side) })
		);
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

// The panels of `group` in tab order, in `allocator`.
fn int[] sorted_tabs(Dock* d, int group, Allocator allocator) @private {
	List{int} out;
	out.init(allocator);
	foreach (i, p : d.panels) if (p.group == group) out.push((int)i);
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

// The first panel of `group` in tab order, or -1.
fn int first_tab(Dock* d, int group) @private {
	int first = -1;
	foreach (i, p : d.panels) {
		if (p.group == group && (first < 0 || p.order < d.panels[first].order)) first = (int)i;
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
	write_string(out, d.panels[n.shown].id);
	out.append_char('}');
}

fn void write_string(DString* out, String s) @private {
	out.append_char('"');
	foreach (c : s) {
		if (c == '"' || c == '\\') out.append_char('\\');
		out.append_char(c);
	}
	out.append_char('"');
}

// Replace the tree with the one `layout` describes.
fn void? read_layout(Dock* d, Object* layout) @private {
	d.nodes.clear();
	d.sizing = -1;
	d.hovered = -1;
	foreach (&p : d.panels) p.group = -1;
	int root = read_node(d, layout, -1)!;
	if (root < 0) root = new_node(d, { .live = true, .parent = -1 });
	d.root = root;

	int first = first_group(d, root);
	foreach (i, &p : d.panels) {
		if (p.group >= 0) continue;
		p.group = first;
		p.order = ++d.orders;
		if (tabs(d, first) == 1) d.nodes[first].shown = (int)i;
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
	if (d.nodes[group].shown >= 0) return group;
	d.nodes[group].live = false;
	return -1;
}
