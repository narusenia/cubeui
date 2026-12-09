// Nodes linked by wires in a pan and zoom view, in the kit's look.
module qbui::kit;
import qbui, qbui::entity, std::math;

alias NodeGraph = headless::NodeGraph;
alias GraphNode = headless::GraphNode;
alias GraphLink = headless::GraphLink;

<*
 A node editor: an entity that draws the nodes of `graph` in the pan and zoom view `view`, with their inputs on the
 left, their outputs on the right and wires between them. A press on a node selects it, Shift adds to the
 selection, and a drag moves the selected nodes. A drag from a port draws a wire that links it to the port of the other
 kind it is dropped on; a drag from a linked input takes its link along. A drag from an empty place selects the nodes
 in a box, and Delete or Backspace deletes the selected ones. The view's zoom scales the nodes. Make one with
 `node_editor`; learn of changes with `on_change` and `on_commit`.
*>
struct NodeEditor {
	NodeGraph graph;
	entity::Handle{PanZoom} view;
	Style style; // the editor's, such as its size
	float press_x, press_y; // where a box selection began, in window pixels
	float box_x, box_y; // the pointer during it
	bool edited; // the drag has changed the graph
	Kept changed; // see `on_change`
	Kept committed; // see `on_commit`
}

<*
 An editor in `view`, made with `pan_zoom` as the app likes; add nodes with `graph.add` and links with `graph.connect`.
*>
fn NodeEditor node_editor(entity::Handle{PanZoom} view, Style style = { .grow = 1 }) {
	return { .view = view, .style = style };
}

<* Send the message of `on` whenever the graph changes, on every step of a drag. *>
fn void entity::Handle{NodeEditor}.on_change(self, Cx* cx, On on) => cx.keep(&self.peek(cx)!!.changed, on);

<*
 Send the message of `on` once a change is done: at the end of a drag that moved nodes or changed a link, and after
 nodes are deleted. A good moment to keep a step of the undo history.
*>
fn void entity::Handle{NodeEditor}.on_commit(self, Cx* cx, On on) => cx.keep(&self.peek(cx)!!.committed, on);

<* Free the graph. *>
fn void NodeEditor.free(&self) {
	self.graph.free();
	self.changed.free();
	self.committed.free();
}

const float NODE_W = 160; // a node's width at zoom 1, in logical pixels
const float NODE_ROW = 24; // the height of its title and of each row of ports
const float PORT = 10; // a port's circle
const float PORT_REACH = 14; // how near a port a wire must be dropped to link to it, in window pixels

fn void node_changed(NodeEditor* self, Cx* cx) @private {
	self.edited = true;
	cx.send(self.changed);
}

fn void node_commit(NodeEditor* self, Cx* cx) @private {
	if (self.edited) cx.send(self.committed);
	self.edited = false;
}

fn double zoom_of(NodeEditor* self, Cx* cx) @private => self.view.peek(cx)!!.x.scale;

<* Select and drag node `node` by its title. *>
fn void NodeEditor.use_node(&self, Cx* cx, int node, PointerEvent e) {
	NodeGraph* g = &self.graph;
	switch (e.kind) {
		case POINTER_DOWN:
			if (e.button != qbui::LEFT_BUTTON) return cx.propagate();
			node = g.raise(node); // drawn over the others from now on
			if (e.mods.shift) {
				g.select(node, add: true);
			} else if (!g.nodes[node].selected) {
				g.select(node);
			}
			g.drag = NODES;
		case POINTER_MOVE:
			if (g.drag != NODES) return cx.skip_render();
			double zoom = zoom_of(self, cx);
			g.move_selected(e.dx / zoom, e.dy / zoom);
			node_changed(self, cx);
		case POINTER_UP:
			if (g.drag != NODES) return cx.skip_render();
			g.drag = NONE;
			node_commit(self, cx);
		default:
	}
}

// A port packed in one handler argument: the node, the port and whether it is an output.
fn int port_arg(int node, int port, bool output) @private => node << 16 | port << 1 | (int)output;

<* Draw a wire from a port, packed by `port_arg`, and link it where it is dropped. *>
fn void NodeEditor.use_port(&self, Cx* cx, int packed, PointerEvent e) {
	NodeGraph* g = &self.graph;
	int node = packed >> 16;
	int port = (packed & 0xFFFF) >> 1;
	bool output = (bool)(packed & 1);
	Measure* at = g.port_at(node, port, output);
	float x = at.x + e.x;
	float y = at.y + e.y;
	switch (e.kind) {
		case POINTER_DOWN:
			if (e.button != qbui::LEFT_BUTTON) return cx.propagate();
			sz links = g.links.len();
			g.start_wire(node, port, output, x, y);
			if (g.links.len() != links) node_changed(self, cx); // a link came loose from the input
		case POINTER_MOVE:
			if (g.drag != WIRE) return cx.skip_render();
			g.wire_x = x;
			g.wire_y = y;
		case POINTER_UP:
			if (g.drag != WIRE) return cx.skip_render();
			if (g.end_wire(x, y, PORT_REACH)) node_changed(self, cx);
			node_commit(self, cx);
		default:
	}
}

<* Select the nodes in a box dragged from an empty place; a press there without Shift unselects them all. *>
fn void NodeEditor.use_background(&self, Cx* cx, PointerEvent e) {
	NodeGraph* g = &self.graph;
	// the area fills the view's content, whose corner is the view's
	PanZoom* v = self.view.peek(cx)!!;
	float x = v.size.x + e.x;
	float y = v.size.y + e.y;
	switch (e.kind) {
		case POINTER_DOWN:
			if (e.button != qbui::LEFT_BUTTON) return cx.propagate();
			if (!e.mods.shift) g.select_none();
			g.drag = BOX;
			self.press_x = self.box_x = x;
			self.press_y = self.box_y = y;
		case POINTER_MOVE:
			if (g.drag != BOX) return cx.skip_render();
			self.box_x = x;
			self.box_y = y;
			g.select_box(self.press_x, self.press_y, x, y, add: e.mods.shift);
		case POINTER_UP:
			if (g.drag != BOX) return cx.skip_render();
			g.drag = NONE;
		default:
	}
}

<* Delete the selected nodes with Delete or Backspace. *>
fn void NodeEditor.use_key(&self, Cx* cx, KeyEvent e) {
	if (e.key != Key.DELETE && e.key != Key.BACKSPACE) return cx.propagate();
	sz before = self.graph.nodes.len();
	self.graph.delete_selected();
	if (self.graph.nodes.len() == before) return cx.skip_render();
	node_changed(self, cx);
	node_commit(self, cx);
}

fn void draw_wire(Canvas* c, float x0, float y0, float x1, float y1, Color color, float width) @private {
	float bend = math::max(math::abs(x1 - x0) / 2, 40f);
	c.begin_path();
	c.move_to(x0, y0);
	c.curve_to(x0 + bend, y0, x1 - bend, y1, x1, y1);
	c.stroke(color, width);
}

// The center of a port in the canvas.
fn float[<2>] port_center(Canvas* c, Measure* at) @private => { at.x + at.w / 2, at.y + at.h / 2 } - c.origin;

<* Draw the links, and the wire being drawn, under the nodes. *>
fn void NodeEditor.draw_wires(&self, Canvas* c, float zoom) {
	NodeGraph* g = &self.graph;
	float width = math::max(1.5f * zoom, 1f);
	foreach (link : g.links) {
		float[<2>] from = port_center(c, g.port_at(link.from, link.from_port, true));
		float[<2>] to = port_center(c, g.port_at(link.to, link.to_port, false));
		bool lit = g.nodes[link.from].selected || g.nodes[link.to].selected;
		draw_wire(c, from.x, from.y, to.x, to.y, lit ? c.theme.primary : c.theme.muted, width);
	}
	if (g.drag != WIRE) return;
	float[<2>] port = port_center(c, g.port_at(g.wire_node, g.wire_port, g.wire_output));
	float[<2>] loose = (float[<2>]) { g.wire_x, g.wire_y } - c.origin;
	if (g.wire_output) {
		draw_wire(c, port.x, port.y, loose.x, loose.y, c.theme.primary, width);
	} else {
		draw_wire(c, loose.x, loose.y, port.x, port.y, c.theme.primary, width);
	}
}

fn void node_port(Cx* cx, NodeEditor* self, int node, int port, bool output, float zoom) @private {
	Theme* t = cx.theme();
	NodeGraph* g = &self.graph;
	bool linked = output ? false : @ok(g.link_into(node, port));
	if (output) foreach (link : g.links) if (link.from == node && link.from_port == port) linked = true;
	float size = PORT * zoom;
	Style dot = {
		.w = size,
		.h = size,
		.rounded = size / 2,
		.bg = linked ? t.primary : t.surface,
		.border = math::max(1.5f * zoom, 1f),
		.border_color = t.primary,
		.cursor = POINTER,
		.measure = g.port_at(node, port, output),
	};
	int arg = port_arg(node, port, output);
	cx.box(
		dot,
		cx.on_pointer_down(&NodeEditor.use_port, arg),
		cx.on_pointer_move(&NodeEditor.use_port, arg),
		cx.on_pointer_up(&NodeEditor.use_port, arg)
	);
}

fn void node_box(Cx* cx, NodeEditor* self, PanZoom* v, int i) @private {
	Theme* t = cx.theme();
	GraphNode* n = &self.graph.nodes[i];
	float zoom = (float)v.x.scale;
	float row_h = NODE_ROW * zoom;
	float pad = t.space * 2 * zoom;
	// whole pixel sizes, so zooming does not make a glyph size for every step
	Style label = { .font_size = math::round(t.font_size.sm * zoom), .color = t.muted, .nowrap = true };
	Style node = {
		.overlay = true,
		.x = (float)v.x.to_view(n.x),
		.y = (float)v.y.to_view(n.y),
		.w = NODE_W * zoom,
		.flex = COLUMN,
		.pb = pad / 2,
		.bg = t.surface,
		.border = 1,
		.border_color = n.selected ? t.primary : t.border,
		.outline = n.selected ? 1 : 0, // thicker when selected, outside, so the content does not move
		.outline_color = t.primary,
		.rounded = t.radius.md * zoom,
		.shadow = { .y = 2, .blur = 8, .color = { 0, 0, 0, 60 } },
		.measure = &n.box,
	};
	cx.@div(
		node,
		cx.on_pointer_down(&NodeEditor.use_node, i),
		cx.on_pointer_move(&NodeEditor.use_node, i),
		cx.on_pointer_up(&NodeEditor.use_node, i)
	) {
		Style title = {
			.flex = ROW,
			.align = CENTER,
			.h = row_h,
			.px = pad,
			.border_bottom = 1,
			.border_color = t.border,
			.cursor = MOVE,
		};
		cx.@div(title) {
			cx.text(n.title, { .font_size = math::round(t.font_size.md * zoom), .nowrap = true, .ellipsis = true });
		};
		int rows = (int)math::max(n.inputs.len, n.outputs.len);
		for (int r = 0; r < rows; r++) {
			cx.@div({ .flex = ROW, .align = CENTER, .h = row_h, .px = pad / 2, .gap = pad / 2 }) {
				if (r < n.inputs.len) {
					node_port(cx, self, i, r, false, zoom);
					cx.text(n.inputs[r], label);
				}
				cx.box({ .grow = 1 });
				if (r < n.outputs.len) {
					cx.text(n.outputs[r], label);
					node_port(cx, self, i, r, true, zoom);
				}
			};
		}
	};
}

<* Draw the editor in its pan and zoom view. *>
fn void NodeEditor.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	Style outer = self.style;
	outer.flex = COLUMN;
	// the view's region takes the focus, and the keys it does not use come up to here
	cx.@div(outer, cx.on_key_down(&NodeEditor.use_key)) {
		headless::@pan_zoom(cx, self.view, { .grow = 1 } ; PanZoom* v) {
			Style area = { .grow = 1, .flex = COLUMN };
			cx.@div(
				area,
				cx.on_pointer_down(&NodeEditor.use_background),
				cx.on_pointer_move(&NodeEditor.use_background),
				cx.on_pointer_up(&NodeEditor.use_background)
			) {
				cx.canvas({ .overlay = true, .w = v.size.w, .h = v.size.h }, &NodeEditor.draw_wires, (float)v.x.scale);
				foreach (int i, &n : self.graph.nodes) node_box(cx, self, v, i);
				if (self.graph.drag == BOX) {
					Style box = {
						.overlay = true,
						.x = math::min(self.press_x, self.box_x) - v.size.x,
						.y = math::min(self.press_y, self.box_y) - v.size.y,
						.w = math::abs(self.box_x - self.press_x) ?: qbui::ZERO, // not the whole width at the press
						.h = math::abs(self.box_y - self.press_y) ?: qbui::ZERO,
						.bg = t.primary.alpha(30),
						.border = 1,
						.border_color = t.primary,
					};
					cx.box(box);
				}
			};
		};
	};
}
