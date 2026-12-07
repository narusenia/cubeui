// The inspector's data: the message log, picking an element, and the window that shows them, in debug builds only.
module qbui @feat(SAFE_MODE); // DEBUG_TOOLS
import qbui::entity, qbui::message, qbui::logging, flex, std::collections::list, std::math;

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

// Note the element at (x, y) of the current window as picked, and select it in the inspector; false in the inspector's
// window.
fn bool pick(App* self, float x, float y) @private {
	if (self.inspector_generation && self.window.root_index == self.inspector_index) return false;
	Element* root = self.root_tree();
	Element* hit = root ? hit_test(root, x, y) : null;
	if (!hit) return false;

	self.picked = hit.key();
	self.picking = false;
	if (self.inspector_generation) {
		entity::Slot* slot = &self.entities.slots[self.inspector_index];
		((Inspector*)slot.value.ptr).reveal(self, hit);
		slot.dirty = true;
	}
	return true;
}

<* With Command and Option held (OVERLAY_MODS), the key that opens and closes the inspector, next to the overlay's. *>
const Key INSPECTOR_KEY = (Key)'j';

<* The inspector window's size, in logical pixels. *>
const int INSPECTOR_WIDTH = 760;
const int INSPECTOR_HEIGHT = 600;

const Color INSPECTOR_BG = { 0x1e, 0x1e, 0x2e, 255 };
const Color INSPECTOR_ROW = { 0x31, 0x32, 0x44, 255 };
const Color INSPECTOR_HOVER = { 0x45, 0x47, 0x5a, 255 };
const Color INSPECTOR_TEXT = { 0xcd, 0xd6, 0xf4, 255 };
const Color INSPECTOR_MUTED = { 0x93, 0x99, 0xb2, 255 };
const Color INSPECTOR_ACCENT = { 0x89, 0xb4, 0xfa, 255 };
const float INSPECTOR_FONT_SIZE = 14;
<* Width of the name column of fields and messages, in logical pixels. *>
const float INSPECTOR_NAME_WIDTH = 130;

<* The left pane's width at first, and its least, in logical pixels. *>
const float INSPECTOR_SIDE = 300;
const float INSPECTOR_SIDE_MIN = 120;
<* Element rows this deep, or less, are open until folded. *>
const int INSPECTOR_OPEN_DEPTH = 2;

<* What the inspector shows. *>
enum InspectorTab : (String label) {
	ENTITIES { "Entities" }, // the live entities; the fields of the selected one
	MESSAGES { "Messages" }, // the message log, newest first
	ELEMENTS { "Elements" }, // the element tree of a window; the style, box and source of the selected element
}

<* The inspector: a view in a window of its own, over the App's data. *>
struct Inspector {
	InspectorTab tab;
	uint selected; // slot index of the entity whose fields are shown
	bool has_selected;
	sz message; // the selected message, counted from the newest
	bool has_message;
	ulong element; // Element.key of the selected element; 0 = none
	List{ulong} toggled; // keys of element rows folded or opened against INSPECTOR_OPEN_DEPTH; in the App's allocator
	float side; // the left pane's width; 0 = INSPECTOR_SIDE
	bool sizing; // the splitter is dragged
	float grab; // where the drag started
	float side_from; // the width when it started
	char[64] query; // the search field's text, which narrows each tab's rows
	sz query_len;
	Scroll scroll; // the left pane
	Scroll details; // the right pane
}

<* Free the folded rows. *>
fn void Inspector.free(&self) => self.toggled.free();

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
	self.details = { };
}

<* Show the fields of the entity at slot `index`. *>
fn void Inspector.select(&self, Cx* cx, uint index) {
	self.has_selected = true;
	self.selected = index;
	self.details = { };
}

<* Show the `i`th newest message. *>
fn void Inspector.select_message(&self, Cx* cx, sz i) {
	self.has_message = true;
	self.message = i;
}

<* Show the element whose key is `key`. *>
fn void Inspector.select_element(&self, Cx* cx, ulong key) {
	self.element = key;
	self.details = { };
}

<* Fold the element row of `key`, or open it. *>
fn void Inspector.fold(&self, Cx* cx, ulong key) => toggle(self, cx.app, key);

<* Outline the element of `key` in its window while the pointer is over its row. *>
fn void Inspector.hover_element(&self, Cx* cx, ulong key, bool over) {
	App* app = cx.app;
	if (over) {
		app.inspected = key;
	} else if (app.inspected == key) {
		app.inspected = 0;
	}
	foreach (w : app.windows) w.redraw = true;
	cx.skip_render();
}

<* Pick the element under the next press in another window. *>
fn void Inspector.pick(&self, Cx* cx) => cx.app.start_picking();

<* Select `e` on the Elements tab, opening the rows above it. *>
fn void Inspector.reveal(&self, App* app, Element* e) {
	self.tab = ELEMENTS;
	self.element = e.key();
	self.details = { };
	int depth = 0;
	for (Element* a = e.parent; a; a = a.parent) depth++;
	for (Element* a = e.parent; a; a = a.parent) {
		depth--;
		if (!row_open(self, a.key(), depth)) toggle(self, app, a.key());
	}
}

// Fold or open the row of `key`, against its default.
fn void toggle(Inspector* self, App* app, ulong key) @private {
	if (!self.toggled.allocator) self.toggled.init(app.allocator);
	foreach (i, k : self.toggled) {
		if (k == key) {
			self.toggled.remove_at(i);
			return;
		}
	}
	self.toggled.push(key);
}

// Whether the row of `key` at `depth` shows its children.
fn bool row_open(Inspector* self, ulong key, int depth) @private {
	bool flipped = false;
	foreach (k : self.toggled) if (k == key) flipped = true;
	return (depth < INSPECTOR_OPEN_DEPTH) != flipped;
}

<* Add typed text to the search field. *>
fn void Inspector.type_query(&self, Cx* cx, TextEvent event) {
	if (event.composing || self.query_len + event.text.len > self.query.len) return;
	self.query[self.query_len:event.text.len] = event.text[..];
	self.query_len += event.text.len;
}

<* Backspace and Escape in the search field; other keys go on. *>
fn void Inspector.query_key(&self, Cx* cx, KeyEvent event) {
	switch (event.key) {
		case BACKSPACE:
			if (!self.query_len) return;
			self.query_len--;
			while (self.query_len > 0 && conv::is_cont(self.query[self.query_len])) self.query_len--;
		case ESCAPE:
			self.query_len = 0;
		default:
			cx.propagate();
	}
}

<* Drag the splitter between the panes. *>
fn void Inspector.size_side(&self, Cx* cx, PointerEvent event) {
	switch (event.kind) {
		case POINTER_DOWN:
			self.sizing = true;
			self.grab = event.x;
			self.side_from = self.side ?: INSPECTOR_SIDE;
		case POINTER_MOVE:
			if (!self.sizing) return cx.skip_render();
			self.side = math::max(self.side_from + event.x - self.grab, INSPECTOR_SIDE_MIN);
		default:
			self.sizing = false;
	}
}

// Whether `s` holds the search text, ignoring case; true while there is none.
fn bool matches(Inspector* self, String s) @private {
	String q = (String)self.query[:self.query_len];
	if (!q.len) return true;
	return s.to_lower_tcopy().contains(q.to_lower_tcopy());
}

<* The tabs and the search field over two panes: the tab's rows, and the details of the selected one. *>
fn void Inspector.render(&self, Cx* cx) {
	Style text = { .color = INSPECTOR_TEXT, .font_size = INSPECTOR_FONT_SIZE };
	cx.@div({ .flex = COLUMN, .gap = 8, .p = 8, .bg = INSPECTOR_BG }) {
		cx.@div({ .gap = 4, .align = CENTER }) {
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
					cx.text(tab.label, text);
				};
			}
			render_search(self, cx);
		};
		cx.@div({ .grow = 1 }) {
			cx.@div({ .flex = COLUMN, .w = self.side ?: INSPECTOR_SIDE, .gap = 2, .scroll = &self.scroll }) {
				switch (self.tab) {
					case ENTITIES: render_entities(self, cx);
					case MESSAGES: render_messages(self, cx);
					case ELEMENTS: render_elements(self, cx);
				}
			};
			cx.@div(
				{ .w = 9, .cursor = EW_RESIZE, .justify = CENTER },
				cx.on_pointer_down(&Inspector.size_side),
				cx.on_pointer_move(&Inspector.size_side),
				cx.on_pointer_up(&Inspector.size_side)
			) {
				cx.box({ .w = 1, .bg = self.sizing ? INSPECTOR_ACCENT : INSPECTOR_ROW });
			};
			cx.@div({ .flex = COLUMN, .grow = 1, .gap = 2, .px = 4, .scroll = &self.details }) {
				switch (self.tab) {
					case ENTITIES: render_fields(self, cx);
					case MESSAGES: render_message(self, cx);
					case ELEMENTS: render_element(self, cx);
				}
			};
		};
	};
}

// The search field: text typed while it has the focus narrows the rows of each tab.
fn void render_search(Inspector* self, Cx* cx) @private {
	bool focused = cx.has_focus();
	Style field = {
		.grow = 1,
		.ml = 8,
		.px = 8,
		.py = 4,
		.gap = 6,
		.align = CENTER,
		.rounded = 6,
		.bg = INSPECTOR_ROW,
		.border = 1,
		.border_color = focused ? INSPECTOR_ACCENT : INSPECTOR_ROW,
		.focusable = true,
		.cursor = TEXT
	};
	cx.@div(field, cx.on_text(&Inspector.type_query), cx.on_key_down(&Inspector.query_key)) {
		cx.icon(Lucide.SEARCH, { .color = INSPECTOR_MUTED, .w = 14 });
		if (self.query_len) {
			cx.text((String)self.query[:self.query_len], { .color = INSPECTOR_TEXT, .font_size = INSPECTOR_FONT_SIZE });
		} else if (!focused) {
			cx.text("Search", { .color = INSPECTOR_MUTED, .font_size = INSPECTOR_FONT_SIZE });
		}
		if (focused) cx.box({ .w = 1, .h = INSPECTOR_FONT_SIZE + 2, .bg = INSPECTOR_TEXT, .text_caret = true });
	};
}

// A row of the left pane: highlighted while `chosen`.
fn Style row_style(bool chosen) @private {
	Style row = { .px = 8, .py = 4, .gap = 8, .rounded = 6, .cursor = POINTER, .hover = { .bg = INSPECTOR_HOVER } };
	if (chosen) row.bg = INSPECTOR_ROW;
	return row;
}

// A row per live entity other than the inspector whose type matches the search.
fn void render_entities(Inspector* self, Cx* cx) @private {
	App* app = cx.app;
	foreach (i, &slot : app.entities.slots) {
		if (!slot.live || (i == app.inspector_index && app.inspector_generation) || !matches(self, slot.name)) continue;
		cx.@div(row_style(self.has_selected && self.selected == i), cx.on_click(&Inspector.select, (uint)i)) {
			cx.textf("#%d", i, style: { .color = INSPECTOR_MUTED, .font_size = INSPECTOR_FONT_SIZE, .w = 32 });
			cx.text(
				slot.name,
				{ .color = INSPECTOR_ACCENT, .font_size = INSPECTOR_FONT_SIZE, .grow = 1, .ellipsis = true }
			);
			cx.textf(
				slot.renders == 1 ? "%d render" : "%d renders",
				slot.renders,
				style: { .color = INSPECTOR_MUTED, .font_size = INSPECTOR_FONT_SIZE }
			);
		};
	}
}

// The fields of the selected entity.
fn void render_fields(Inspector* self, Cx* cx) @private {
	App* app = cx.app;
	if (!self.has_selected || self.selected >= app.entities.slots.len() || !app.entities.slots[self.selected].live) {
		return hint(cx, "Select an entity");
	}
	entity::Slot* slot = &app.entities.slots[self.selected];
	heading(cx, slot.name);
	if (!slot.describe) return;
	DString fields;
	fields.tinit();
	slot.describe(&fields, slot.value.ptr);
	name_values(cx, fields.str_view());
}

// A row per logged message, newest first, whose type, label or value matches the search.
fn void render_messages(Inspector* self, Cx* cx) @private {
	App* app = cx.app;
	if (!app.logged_count()) return hint(cx, "No messages yet");
	for (sz i = 0; i < app.logged_count(); i++) {
		LogEntry* e = app.logged(i);
		if (!matches(self, e.type) && !matches(self, e.label) && !matches(self, e.value)) continue;
		cx.@div(row_style(self.has_message && self.message == i), cx.on_click(&Inspector.select_message, i)) {
			cx.textf("#%d", e.entity, style: { .color = INSPECTOR_MUTED, .font_size = INSPECTOR_FONT_SIZE, .w = 32 });
			cx.text(e.label, { .color = INSPECTOR_ACCENT, .font_size = INSPECTOR_FONT_SIZE });
			cx.text(
				e.value,
				{ .color = INSPECTOR_TEXT, .font_size = INSPECTOR_FONT_SIZE, .grow = 1, .ellipsis = true }
			);
		};
	}
}

// The selected message: its entity, handler and value.
fn void render_message(Inspector* self, Cx* cx) @private {
	App* app = cx.app;
	if (!self.has_message || self.message >= app.logged_count()) return hint(cx, "Select a message");
	LogEntry* e = app.logged(self.message);
	heading(cx, e.label);
	name_value(cx, "entity", string::tformat("#%d %s", e.entity, e.type));
	name_values(cx, e.value);
}

// The pick button, then the element tree of the window that is not the inspector's; a flat list of the matching
// elements while there is a search.
fn void render_elements(Inspector* self, Cx* cx) @private {
	App* app = cx.app;
	Style button = {
		.px = 10,
		.py = 4,
		.mb = 4,
		.gap = 6,
		.align = CENTER,
		.rounded = 6,
		.bg = INSPECTOR_ROW,
		.cursor = POINTER,
		.hover = { .bg = INSPECTOR_HOVER }
	};
	cx.@div(button, cx.on_click(&Inspector.pick)) {
		cx.icon(Lucide.MOUSE_POINTER_CLICK, { .color = app.picking ? INSPECTOR_ACCENT : INSPECTOR_MUTED, .w = 14 });
		cx.text(
			app.picking ? "Click an element in the window" : "Pick an element",
			{ .color = INSPECTOR_TEXT, .font_size = INSPECTOR_FONT_SIZE }
		);
	};
	Element* root = inspected_tree(app);
	if (!root) return hint(cx, "No other window");
	if (self.query_len) {
		render_matches(self, cx, root);
	} else {
		render_row(self, cx, root, 0);
	}
}

// The row of `e` at `depth`, then its children's while it is open.
fn void render_row(Inspector* self, Cx* cx, Element* e, int depth) @private {
	ulong key = e.key();
	bool open = row_open(self, key, depth);
	Style row = row_style(self.element == key);
	row.pl = 4 + (float)depth * 12;
	row.py = 2;
	row.gap = 4;
	row.align = CENTER;
	cx.@div(row, cx.on_click(&Inspector.select_element, key), cx.on_hover(&Inspector.hover_element, key)) {
		if (e.first_child) {
			cx.@div({ .w = 14 }, cx.on_click(&Inspector.fold, key)) {
				cx.icon(open ? Lucide.CHEVRON_DOWN : Lucide.CHEVRON_RIGHT, { .color = INSPECTOR_MUTED, .w = 14 });
			};
		} else {
			cx.box({ .w = 14 });
		}
		element_row_text(cx, e);
	};
	if (!open) return;
	for (Element* c = e.first_child; c; c = c.next) render_row(self, cx, c, depth + 1);
}

// A row for each element under `e` whose kind, text or source matches the search.
fn void render_matches(Inspector* self, Cx* cx, Element* e) @private {
	if (matches(self, element_label(cx.app, e)) || matches(self, source_of(e))) {
		ulong key = e.key();
		cx.@div(
			row_style(self.element == key),
			cx.on_click(&Inspector.select_element, key),
			cx.on_hover(&Inspector.hover_element, key)
		) {
			element_row_text(cx, e);
		};
	}
	for (Element* c = e.first_child; c; c = c.next) render_matches(self, cx, c);
}

fn void element_row_text(Cx* cx, Element* e) @private {
	cx.text(element_label(cx.app, e), { .color = INSPECTOR_ACCENT, .font_size = INSPECTOR_FONT_SIZE, .nowrap = true });
	cx.text(
		source_of(e),
		{ .color = INSPECTOR_MUTED, .font_size = INSPECTOR_FONT_SIZE - 1, .grow = 1, .ellipsis = true }
	);
}

// The selected element: what made it, its box as laid out, and the style fields that are set.
fn void render_element(Inspector* self, Cx* cx) @private {
	Element* root = inspected_tree(cx.app);
	Element* e = root && self.element ? find_element(root, self.element) : null;
	if (!e) return hint(cx, "Select or pick an element");
	heading(cx, element_label(cx.app, e));
	name_value(cx, "source", source_of(e));

	section(cx, "Box");
	flex::Style l = e.style.layout();
	flex::Rect r = e.rect;
	float b = e.style.border;
	name_value(cx, "size", string::tformat("%g × %g at %g, %g", r.w, r.h, r.x, r.y));
	name_value(cx, "margin", edges(l.margin, 0));
	name_value(cx, "border", string::tformat("%g", b));
	name_value(cx, "padding", edges(l.padding, b));

	section(cx, "Style");
	DString style;
	style.tinit();
	describe_style(&style, &e.style);
	if (!style.len()) return hint(cx, "Nothing set");
	name_values(cx, style.str_view());
}

// Top, right, bottom and left, less `less` each.
fn String edges(flex::Edges e, float less) @private {
	return string::tformat("%g %g %g %g", e.top - less, e.right - less, e.bottom - less, e.left - less);
}

<*
 Write the fields of `s` that are set, one `name = value` line each, as the inspector shows them: fields that are zero
 are the defaults and left out, and a struct field without a format of its own one level down (`hover.bg = ...`).
*>
fn void describe_style(DString* out, Style* s) {
	$foreach $m : Style::members:
		$if $Typeof(s.$m)::kind == STRUCT &&& $Typeof(s.$m)::typeid != Color::typeid &&& !$defined(s.$m.to_format):
			$foreach $f : $Typeof(s.$m)::members:
				if (!all_zero(&s.$m.$f, $Typeof(s.$m.$f)::size)) @name_value(out, $m.name +++ "." +++ $f.name, s.$m.$f);
			$endforeach
		$else
			if (!all_zero(&s.$m, $Typeof(s.$m)::size)) @name_value(out, $m.name, s.$m);
		$endif
	$endforeach
}

macro void @name_value(DString* out, String name, value) @private {
	$switch $Typeof(value):
		$case void*:
		$case Scroll*:
		$case Measure*:
			out.appendf("%s = set\n", name); // an address says nothing
		$case float:
			out.appendf("%s = %g\n", name, value);
		$case Color:
			out.appendf("%s = %s\n", name, hex(value));
		$default:
			out.appendf("%s = %s\n", name, value);
	$endswitch
}

fn bool all_zero(void* p, sz n) @private {
	char* c = p;
	for (sz i = 0; i < n; i++) if (c[i]) return false;
	return true;
}

// The element's kind, with its text, view or content.
fn String element_label(App* app, Element* e) @private {
	if (e.view_generation) {
		return e.view_index < app.entities.slots.len() ? string::tformat(
			"view %s",
			app.entities.slots[e.view_index].name
		)
			: "view";
	}
	if (e.text.len) return string::tformat("text \"%s\"", e.text.len > 40 ? e.text[:40].tconcat("…") : e.text);
	if (e.image.width) return "image";
	if (e.canvas) return "canvas";
	if (e.icon) return "icon";
	if (e.shader) return "shader";
	if (e.popup) return "popup";
	return "div";
}

// The file name and line of the element macro call that made `e`.
fn String source_of(Element* e) @private {
	sz slash = e.file.rindex_of("/") ?? -1;
	return string::tformat("%s:%d", e.file[slash + 1..], e.line);
}

// The element of `key` under `e`; null when none.
fn Element* find_element(Element* e, ulong key) @private {
	if (e.key() == key) return e;
	for (Element* c = e.first_child; c; c = c.next) {
		Element* found = find_element(c, key);
		if (found) return found;
	}
	return null;
}

<* The element tree of the first window that does not show the inspector; null when there is none. *>
fn Element* inspected_tree(App* self) {
	Window* current = self.window;
	defer self.window = current;
	foreach (w : self.windows) {
		if (self.inspector_generation && w.root_index == self.inspector_index) continue;
		self.window = w;
		return self.root_tree();
	}
	return null;
}

fn void hint(Cx* cx, String s) @private {
	cx.text(s, { .color = INSPECTOR_MUTED, .font_size = INSPECTOR_FONT_SIZE, .p = 8 });
}

fn void heading(Cx* cx, String s) @private {
	cx.text(s, { .color = INSPECTOR_ACCENT, .font_size = INSPECTOR_FONT_SIZE + 1, .py = 4 });
}

fn void section(Cx* cx, String s) @private {
	cx.text(s, { .color = INSPECTOR_MUTED, .font_size = INSPECTOR_FONT_SIZE - 1, .pt = 10, .pb = 2 });
}

// A row per `name = value` line of `lines`.
fn void name_values(Cx* cx, String lines) @private {
	foreach (line : lines.tsplit("\n")) {
		if (!line.len) continue;
		sz eq = line.index_of(" = ") ?? line.len;
		name_value(cx, line[:eq], eq < line.len ? line[eq + 3..] : "");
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
