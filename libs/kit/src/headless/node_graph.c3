// Nodes with input and output ports, links between them, and the selection and drags of a node editor.
module qbui::kit::headless;
import qbui, std::collections::list, std::math;

<* A node: a title, ports on its left (inputs) and right (outputs), and where it sits in content units. *>
struct GraphNode {
	String title; // owned
	String[] inputs; // their names; owned
	String[] outputs;
	double x, y; // the top-left corner, in content units
	bool selected;
	Measure box; // where the skin laid the node out, for box selection
	Measure[] ports; // where the skin laid out each port, inputs then outputs; owned
}

<* A link from output `from_port` of node `from` to input `to_port` of node `to`. *>
struct GraphLink {
	int from, from_port;
	int to, to_port;
}

<* What a drag in a node editor does. *>
enum GraphDrag {
	NONE,
	NODES, // moves the selected nodes
	WIRE, // draws a link from a port
	BOX, // selects the nodes in a box
}

<*
 Nodes and the links between them: an output feeds any number of inputs, an input takes one link, and no link closes
 a loop. Holds the selection and the drag a skin drives with its pointer handlers. Free it with `free`.
*>
struct NodeGraph {
	List{GraphNode} nodes;
	List{GraphLink} links;
	GraphDrag drag;
	int wire_node, wire_port; // the port a wire is drawn from
	bool wire_output; // whether that port is an output
	float wire_x, wire_y; // the wire's loose end, in window pixels
}

<* Add a node at `x`, `y` with ports named `inputs` and `outputs`, copied; returns its index. *>
fn int NodeGraph.add(&self, String title, double x, double y, String[] inputs = { }, String[] outputs = { }) {
	GraphNode node = { .title = title.copy(mem), .x = x, .y = y };
	node.inputs = mem::new_array(String, inputs.len);
	foreach (i, name : inputs) node.inputs[i] = name.copy(mem);
	node.outputs = mem::new_array(String, outputs.len);
	foreach (i, name : outputs) node.outputs[i] = name.copy(mem);
	node.ports = mem::new_array(Measure, inputs.len + outputs.len);
	self.nodes.push(node);
	return (int)self.nodes.len() - 1;
}

fn void free_node(GraphNode* node) @private {
	node.title.free(mem);
	foreach (name : node.inputs) name.free(mem);
	foreach (name : node.outputs) name.free(mem);
	mem::free(node.inputs);
	mem::free(node.outputs);
	mem::free(node.ports);
}

<* Free the nodes and the links. *>
fn void NodeGraph.free(&self) {
	foreach (&node : self.nodes) free_node(node);
	self.nodes.free();
	self.links.free();
}

<* Where port `port` of `node` was laid out: an input, or with `output` an output. *>
fn Measure* NodeGraph.port_at(&self, int node, int port, bool output) {
	GraphNode* n = &self.nodes[node];
	return &n.ports[output ? n.inputs.len + port : port];
}

<* The link into input `port` of `node`, if any. *>
fn GraphLink*? NodeGraph.link_into(&self, int node, int port) {
	foreach (&link : self.links) if (link.to == node && link.to_port == port) return link;
	return NOT_FOUND~;
}

// Whether `to` can be reached from `from` along links, which a link from `to` back to `from` would make a loop.
fn bool reaches(NodeGraph* self, int from, int to) @private {
	bool found;
	@pool() {
		bool[] seen = mem::temp_array(bool, self.nodes.len()); // each node once, not each path to it
		found = reaches_unseen(self, from, to, seen);
	};
	return found;
}

fn bool reaches_unseen(NodeGraph* self, int from, int to, bool[] seen) @private {
	if (from == to) return true;
	if (from < 0 || from >= seen.len || seen[from]) return false;
	seen[from] = true;
	foreach (link : self.links) if (link.from == from && reaches_unseen(self, link.to, to, seen)) return true;
	return false;
}

<*
 Link output `from_port` of `from` to input `to_port` of `to`, in place of the link that input had; false, changing
 nothing, when it would close a loop.
*>
fn bool NodeGraph.connect(&self, int from, int from_port, int to, int to_port) {
	if (reaches(self, to, from)) return false;
	self.disconnect(to, to_port);
	self.links.push({ from, from_port, to, to_port });
	return true;
}

<* Remove the link into input `port` of `node`, if any. *>
fn void NodeGraph.disconnect(&self, int node, int port) {
	foreach (i, link : self.links) {
		if (link.to == node && link.to_port == port) {
			self.links.remove_at(i);
			return;
		}
	}
}

<* Select `node`; without `add` the others are unselected, and with it `node` toggles. *>
fn void NodeGraph.select(&self, int node, bool add = false) {
	if (add) {
		self.nodes[node].selected = !self.nodes[node].selected;
		return;
	}
	foreach (i, &n : self.nodes) n.selected = i == node;
}

<*
 Move `node` to the end of the list, where it is drawn over the others, renumbering the links; returns its new index.
*>
fn int NodeGraph.raise(&self, int node) {
	int last = (int)self.nodes.len() - 1;
	if (node == last) return node;
	GraphNode moved = self.nodes[node];
	self.nodes.remove_at(node);
	self.nodes.push(moved);
	foreach (&link : self.links) {
		link.from = renumbered(link.from, node, last);
		link.to = renumbered(link.to, node, last);
	}
	return last;
}

// Where node `i` is once node `moved` went to `last`.
fn int renumbered(int i, int moved, int last) @private => i == moved ? last : i > moved ? i - 1 : i;

<* Unselect every node. *>
fn void NodeGraph.select_none(&self) {
	foreach (&n : self.nodes) n.selected = false;
}

<* Move the selected nodes by `dx`, `dy` content units. *>
fn void NodeGraph.move_selected(&self, double dx, double dy) {
	foreach (&n : self.nodes) {
		if (!n.selected) continue;
		n.x += dx;
		n.y += dy;
	}
}

<*
 Select the nodes whose laid-out box meets the window rectangle from `x0`, `y0` to `x1`, `y1`, in either order; with
 `add` they join the selection.
*>
fn void NodeGraph.select_box(&self, float x0, float y0, float x1, float y1, bool add = false) {
	float left = math::min(x0, x1);
	float right = math::max(x0, x1);
	float top = math::min(y0, y1);
	float bottom = math::max(y0, y1);
	foreach (&n : self.nodes) {
		Measure* b = &n.box;
		bool meets = b.x < right && b.x + b.w > left && b.y < bottom && b.y + b.h > top;
		n.selected = meets || (add && n.selected);
	}
}

<* Delete the selected nodes and their links; the nodes after them move down in the list, and the links follow. *>
fn void NodeGraph.delete_selected(&self) {
	self.drag = NONE; // a drag may hold a node that goes
	for (int i = (int)self.nodes.len() - 1; i >= 0; i--) {
		if (!self.nodes[i].selected) continue;
		for (sz l = self.links.len(); l > 0; l--) {
			GraphLink* link = &self.links[l - 1];
			if (link.from == i || link.to == i) self.links.remove_at(l - 1);
		}
		foreach (&link : self.links) {
			if (link.from > i) link.from--;
			if (link.to > i) link.to--;
		}
		free_node(&self.nodes[i]);
		self.nodes.remove_at(i);
	}
}

<*
 Start drawing a wire from a port, its loose end at window pixels `x`, `y`. From an input that has a link, the link
 comes loose: the wire starts at the output it came from, so it can be moved to another input or dropped.
*>
fn void NodeGraph.start_wire(&self, int node, int port, bool output, float x, float y) {
	self.drag = WIRE;
	self.wire_node = node;
	self.wire_port = port;
	self.wire_output = output;
	self.wire_x = x;
	self.wire_y = y;
	if (output) return;
	if (try link = self.link_into(node, port)) {
		self.wire_node = link.from;
		self.wire_port = link.from_port;
		self.wire_output = true;
		self.disconnect(node, port);
	}
}

<*
 The port nearest window pixels `x`, `y`, within `reach` pixels, of the kind a wire from the other kind ends on:
 inputs when `output`, else outputs; as node and port.
*>
fn int[2]? NodeGraph.port_near(&self, float x, float y, bool output, float reach) {
	int[2]? best = NOT_FOUND~;
	float nearest = reach * reach;
	foreach (int i, &n : self.nodes) {
		int count = (int)(output ? n.inputs.len : n.outputs.len);
		for (int p = 0; p < count; p++) {
			Measure* at = self.port_at(i, p, !output);
			float dx = at.x + at.w / 2 - x;
			float dy = at.y + at.h / 2 - y;
			if (dx * dx + dy * dy > nearest) continue;
			nearest = dx * dx + dy * dy;
			best = (int[2]) { i, p };
		}
	}
	return best;
}

<*
 End the wire at window pixels `x`, `y`: link it to the port of the other kind within `reach` pixels; true when a
 link was made.
*>
fn bool NodeGraph.end_wire(&self, float x, float y, float reach) {
	self.drag = NONE;
	int[2]? target = self.port_near(x, y, self.wire_output, reach);
	if (catch target) return false;
	if (target[0] == self.wire_node) return false;
	if (self.wire_output) return self.connect(self.wire_node, self.wire_port, target[0], target[1]);
	return self.connect(target[0], target[1], self.wire_node, self.wire_port);
}
