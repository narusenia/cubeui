// The inspector's data: the message log, picking an element, and the window that shows them, in debug builds only.
module cubeui @feat(SAFE_MODE); // DEBUG_TOOLS
import cubeui::entity, cubeui::message, cubeui::logging;

<* How many delivered messages the log keeps; older ones are dropped. *>
const sz MESSAGE_LOG_SIZE = 200;

<* Start or stop logging delivered messages; stopping clears the log. *>
fn void App.log_messages(&self, bool on) {
	self.logging = on;
	if (!on) free_log(self);
}

<*
 The `i`th newest logged message.
 @require i >= 0 && i < self.logged_count()
*>
fn LogEntry* App.logged(&self, sz i) {
	sz n = self.log.len();
	return &self.log[(self.log_next + n - 1 - i) % n];
}

<* How many messages the log holds. *>
fn sz App.logged_count(&self) => self.log.len();

// Note that `e` goes to the entity in `slot`, before it is delivered, while its message is valid.
fn void log_message(App* self, Envelope* e, entity::Slot* slot) @private {
	if (self.inspector_generation && e.index == self.inspector_index) return; // its own tabs and rows
	self.log_changed = true;
	LogEntry entry = { .entity = e.index, .type = slot.name, .label = e.label };
	if (e.describe) {
		@pool() {
			DString value;
			value.tinit();
			e.describe(&value, e.msg);
			entry.value = value.str_view().copy(self.allocator); // a DString's view cannot be freed on its own
		};
	}
	if (!self.log.allocator) self.log.init(self.allocator);
	if (self.log.len() < MESSAGE_LOG_SIZE) {
		self.log.push(entry);
		self.log_next = self.log.len() % MESSAGE_LOG_SIZE;
		return;
	}
	self.log[self.log_next].value.free(self.allocator);
	self.log[self.log_next] = entry;
	self.log_next = (self.log_next + 1) % MESSAGE_LOG_SIZE;
}

fn void free_log(App* self) @private {
	foreach (entry : self.log) entry.value.free(self.allocator);
	self.log.free();
	self.log_next = 0;
}

<* Pick the element under the next press in a window other than the inspector's, instead of pressing it. *>
fn void App.start_picking(&self) => self.picking = true;

// Note the element at (x, y) of the current window and its ancestors in `picked`; false in the inspector's window.
fn bool pick(App* self, float x, float y) @private {
	if (self.inspector_generation && self.window.root_index == self.inspector_index) return false;
	Element* root = self.root_tree();
	Element* hit = root ? hit_test(root, x, y) : null;
	if (!hit) return false;

	if (!self.picked) self.picked.init(self.allocator);
	self.picked.clear();
	for (Element* e = hit; e; e = e.parent) describe_element(&self.picked, e);
	self.picking = false;
	if (self.inspector_generation) self.entities.slots[self.inspector_index].dirty = true;
	return true;
}

<* With Command and Option held (OVERLAY_MODS), the key that opens and closes the inspector, next to the overlay's. *>
const Key INSPECTOR_KEY = (Key)'j';

<* The inspector window's size, in logical pixels. *>
const int INSPECTOR_WIDTH = 440;
const int INSPECTOR_HEIGHT = 560;

const Color INSPECTOR_BG = { 0x1e, 0x1e, 0x2e, 255 };
const Color INSPECTOR_ROW = { 0x31, 0x32, 0x44, 255 };
const Color INSPECTOR_HOVER = { 0x45, 0x47, 0x5a, 255 };
const Color INSPECTOR_TEXT = { 0xcd, 0xd6, 0xf4, 255 };
const Color INSPECTOR_MUTED = { 0x93, 0x99, 0xb2, 255 };
const Color INSPECTOR_ACCENT = { 0x89, 0xb4, 0xfa, 255 };
const float INSPECTOR_FONT_SIZE = 14;
<* Width of the name column of fields and messages, in logical pixels. *>
const float INSPECTOR_NAME_WIDTH = 130;

<* What the inspector shows. *>
enum InspectorTab {
	ENTITIES, // the live entities; the fields of the selected one
	MESSAGES, // the message log, newest first
	ELEMENTS, // picking an element, and the picked one
}

<* The inspector: a view in a window of its own, over the App's data. *>
struct Inspector {
	InspectorTab tab;
	uint selected; // slot index of the entity whose fields are shown
	bool has_selected;
	Scroll scroll;
}

<* Open or close the inspector on INSPECTOR_KEY; true when it was that key, which then goes to no entity. *>
fn bool App.inspector_key(&self, Event event) {
	Modifiers m = event.mods;
	Modifiers want = OVERLAY_MODS;
	if (event.key != INSPECTOR_KEY || m.cmd != want.cmd || m.alt != want.alt || m.ctrl != want.ctrl
		|| m.shift != want.shift) {
		return false;
	}
	if (event.kind == KEY_DOWN && !event.repeat) self.toggle_inspector();
	return true;
}

<* Open the inspector in a window of its own, or close it when it is open. Needs a platform to open windows. *>
fn void App.toggle_inspector(&self) {
	if (self.inspector_generation) {
		Window* w = inspector_window(self);
		if (w) self.close_window(w); // forgets the inspector
		return;
	}
	if (!self.platform) {
		logging::warn("the inspector needs an open window");
		return;
	}

	Window* current = self.window;
	entity::Handle{Inspector} h = entity::create(self, (Inspector) { });
	Surface? surface = self.platform.open_window(
		{ .title = "inspector", .width = INSPECTOR_WIDTH, .height = INSPECTOR_HEIGHT, .always_on_top = true }
	);
	if (catch surface) {
		(void)h.release(self);
		return; // the platform logged why
	}
	self.add_window(surface, h.index, h.generation);
	self.window = current;
	self.inspector_index = h.index;
	self.inspector_generation = h.generation;
	self.log_messages(true);
}

// The window that shows the inspector; null when it is not open.
fn Window* inspector_window(App* self) @private {
	foreach (w : self.windows) {
		if (w.root_index == self.inspector_index && w.root_generation == self.inspector_generation) return w;
	}
	return null;
}

// Called as `w` closes: release the inspector when `w` showed it, and close the inspector when it would be left alone.
fn void close_inspector_with(App* self, Window* w) @private {
	if (!self.inspector_generation) return;
	if (w.root_index == self.inspector_index && w.root_generation == self.inspector_generation) {
		entity::Handle{Inspector} h = { self.inspector_index, self.inspector_generation };
		self.inspector_generation = 0;
		(void)h.release(self);
		self.picking = false;
		self.log_messages(false);
		return;
	}

	int open;
	foreach (other : self.windows) if (other != w && other.surface) open++;
	Window* inspector = inspector_window(self);
	if (open == 1 && inspector && inspector.surface) self.close_window(inspector);
}

// Render the inspector again after a frame in which other entities rendered or messages were logged.
fn void refresh_inspector(App* self, bool others_changed) @private {
	if (self.inspector_generation && others_changed) self.entities.slots[self.inspector_index].dirty = true;
}

<* Show `tab`, scrolled to the top. *>
fn void Inspector.show(&self, Cx* cx, InspectorTab tab) {
	self.tab = tab;
	self.scroll = { };
}

<* Show the fields of the entity at slot `index`, or hide them when they are shown. *>
fn void Inspector.select(&self, Cx* cx, uint index) {
	self.has_selected = !self.has_selected || self.selected != index;
	self.selected = index;
}

<* Pick the element under the next press in another window. *>
fn void Inspector.pick(&self, Cx* cx) => cx.app.start_picking();

<* The tabs, and the selected one's list. *>
fn void Inspector.render(&self, Cx* cx) {
	Style text = { .color = INSPECTOR_TEXT, .font_size = INSPECTOR_FONT_SIZE };
	cx.@div({ .flex = COLUMN, .gap = 8, .p = 8, .bg = INSPECTOR_BG }) {
		cx.@div({ .gap = 4 }) {
			foreach (tab : InspectorTab::values) {
				Style button = {
					.px = 10,
					.py = 4,
					.rounded = 6,
					.cursor = POINTER,
					.hover = { .bg = INSPECTOR_HOVER }
				};
				if (tab == self.tab) button.bg = INSPECTOR_ROW;
				cx.@div(button, cx.on_click(&Inspector.show, tab)) {
					cx.text(tab_name(tab), text);
				};
			}
		};
		cx.@div({ .flex = COLUMN, .grow = 1, .gap = 2, .scroll = &self.scroll }) {
			switch (self.tab) {
				case ENTITIES: self.render_entities(cx, text);
				case MESSAGES: render_messages(cx, text);
				case ELEMENTS: render_picked(cx, text);
			}
		};
	};
}

fn String tab_name(InspectorTab tab) @private {
	switch (tab) {
		case ENTITIES: return "Entities";
		case MESSAGES: return "Messages";
		case ELEMENTS: return "Elements";
	}
}

<* A row per live entity other than the inspector, with the fields of the selected one under its row. *>
fn void Inspector.render_entities(&self, Cx* cx, Style text) {
	App* app = cx.app;
	foreach (i, &slot : app.entities.slots) {
		if (!slot.live || (i == app.inspector_index && app.inspector_generation)) continue;
		bool open = self.has_selected && self.selected == i;
		Style row = {
			.px = 10,
			.py = 6,
			.gap = 8,
			.rounded = 6,
			.cursor = POINTER,
			.hover = { .bg = INSPECTOR_HOVER }
		};
		row.bg = open ? INSPECTOR_ROW : { };
		cx.@div(row, cx.on_click(&Inspector.select, (uint)i)) {
			cx.textf("#%d", i, style: { .color = INSPECTOR_MUTED, .font_size = INSPECTOR_FONT_SIZE, .w = 32 });
			cx.text(slot.name, { .color = INSPECTOR_ACCENT, .font_size = INSPECTOR_FONT_SIZE, .grow = 1 });
			cx.textf(
				slot.renders == 1 ? "%d render" : "%d renders",
				slot.renders,
				style: { .color = INSPECTOR_MUTED, .font_size = INSPECTOR_FONT_SIZE }
			);
		};
		if (!open || !slot.describe) continue;
		DString fields;
		fields.tinit();
		slot.describe(&fields, slot.value.ptr);
		cx.@div({ .flex = COLUMN, .gap = 2, .px = 50, .py = 6 }) {
			foreach (line : fields.str_view().tsplit("\n")) {
				if (!line.len) continue;
				sz eq = line.index_of(" = ") ?? line.len;
				name_value(cx, line[:eq], eq < line.len ? line[eq + 3..] : "");
			}
		};
	}
}

// A row of a muted name in a fixed column and its value.
fn void name_value(Cx* cx, String name, String value) @private {
	cx.@div({ .gap = 8 }) {
		cx.text(
			name,
			{ .color = INSPECTOR_MUTED, .font_size = INSPECTOR_FONT_SIZE, .w = INSPECTOR_NAME_WIDTH, .ellipsis = true }
		);
		cx.text(value, { .color = INSPECTOR_TEXT, .font_size = INSPECTOR_FONT_SIZE, .grow = 1 });
	};
}

fn void render_messages(Cx* cx, Style text) @private {
	App* app = cx.app;
	if (!app.logged_count()) cx.text(
		"No messages yet",
		{ .color = INSPECTOR_MUTED, .font_size = INSPECTOR_FONT_SIZE, .p = 10 }
	);
	for (sz i = 0; i < app.logged_count(); i++) {
		LogEntry* e = app.logged(i);
		Style row = { .px = 10, .py = 5, .gap = 8, .rounded = 6 };
		if (i % 2 == 0) row.bg = INSPECTOR_ROW;
		cx.@div(row) {
			cx.textf(
				"#%d %s",
				e.entity,
				e.type,
				style: {
					.color = INSPECTOR_MUTED,
					.font_size = INSPECTOR_FONT_SIZE,
					.w = INSPECTOR_NAME_WIDTH,
					.ellipsis = true
				}
			);
			cx.text(e.label, { .color = INSPECTOR_ACCENT, .font_size = INSPECTOR_FONT_SIZE });
			cx.text(e.value, { .color = INSPECTOR_TEXT, .font_size = INSPECTOR_FONT_SIZE, .grow = 1 });
		};
	}
}

fn void render_picked(Cx* cx, Style text) @private {
	App* app = cx.app;
	Style button = {
		.px = 12,
		.py = 6,
		.rounded = 6,
		.bg = INSPECTOR_ROW,
		.cursor = POINTER,
		.hover = { .bg = INSPECTOR_HOVER }
	};
	cx.@div({ .gap = 10, .align = CENTER, .py = 4 }) {
		cx.@div(button, cx.on_click(&Inspector.pick)) {
			cx.text(app.picking ? "Picking..." : "Pick an element", text);
		};
		if (app.picking) cx.text(
			"click one in another window",
			{ .color = INSPECTOR_MUTED, .font_size = INSPECTOR_FONT_SIZE }
		);
	};
	// each line: the element with its style, then "  @file:line"; the picked one first, then its ancestors
	bool first = true;
	foreach (line : app.picked.str_view().tsplit("\n")) {
		if (!line.len) continue;
		sz at = line.rindex_of("  @") ?? line.len;
		Style row = { .flex = COLUMN, .gap = 2, .px = 10, .py = 6, .rounded = 6 };
		if (first) row.bg = INSPECTOR_ROW;
		cx.@div(row) {
			if (at < line.len) cx.text(
				line[at + 3..],
				{ .color = first ? INSPECTOR_ACCENT : INSPECTOR_TEXT, .font_size = INSPECTOR_FONT_SIZE }
			);
			cx.text(line[:at], { .color = INSPECTOR_MUTED, .font_size = INSPECTOR_FONT_SIZE - 1 });
		};
		first = false;
	}
}
