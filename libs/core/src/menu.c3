// Menus: the menu bar and context menus, shown by the OS where it has them and drawn by the kit where it does not.
module qbui;
import qbui::entity, std::collections::list;

<*
 One item of a menu: a command, a submenu, or a separator. Build items in render, with the message from `cx.handler`:
 `{ .label = "Save", .keys = "primary+s", .on = cx.handler(&Editor.save) }`.
*>
struct MenuItem {
	String label; // empty with no items: a separator line
	String keys; // a chord as `on_key` reads it ("primary+s"): shown beside the label, and pressed anywhere it sends `on`
	On on; // the message the item sends, from `cx.handler`
	MenuItem[] items; // a submenu; a menu of the menu bar holds its items here
	bool disabled;
	bool checked; // shows a check mark before the label, for settings that are on
	Icon icon; // before the label in menus qbui draws, where a check mark takes its place; native menus show none
	ulong id; // set by the App on its copy: what MENU events carry when the item is chosen; 0 = sends nothing
}

<* How a platform shows menus. *>
enum MenuSupport {
	NONE, // no native menus: the kit draws them in the window
	NATIVE, // the OS shows them; the App takes their keys
	NATIVE_KEYS, // the OS shows them and takes their keys
}

<* Ids of context menu items start here, after those of the menu bar. *>
const ulong CONTEXT_MENU_IDS = 1ul << 32;

<* A menu item that sends a message, with its id and parsed chord. *>
struct MenuEntry @private {
	MenuItem* item;
	Chord chord;
	bool has_chord;
}

<* The App's menus, copied out of the render that set them. *>
struct Menus {
	DynamicArenaAllocator bar_arena;
	DynamicArenaAllocator context_arena;
	MenuItem[] bar;
	List{MenuEntry} bar_entries; // by id - 1
	MenuSupport support;
	ulong hash; // of the bar as last set, so the same bar set again by each render changes nothing
	MenuItem[] context; // the open context menu, while the kit draws it
	List{MenuEntry} context_entries; // by id - CONTEXT_MENU_IDS - 1
	float context_x, context_y;
	bool context_open;
	bool draw_context; // the kit draws context menus also where the OS has them, in the app's own look
	int open; // the kit's menu bar: the menu that is open, -1 for none
	uint watcher; // the entity that `watch_menus` renders again when they change; generation 0 = none
	uint watcher_generation;
}

<*
 Show `menus` as the window's menu bar: the OS's on macOS and Windows, drawn by the kit's `MenuBar` elsewhere. Call it
 in a render; setting the same menus again changes nothing. Their keys work in every window of the App.
*>
fn void Cx.set_menu_bar(&self, MenuItem[] menus) {
	App* app = self.app;
	Menus* m = &app.menus;
	ulong hash = hash_items(14695981039346656037, menus);
	if (m.bar_entries.allocator && hash == m.hash) return;

	init_menus(app);
	m.bar_arena.reset();
	m.bar_entries.clear();
	m.bar = copy_items(&m.bar_arena, menus, &m.bar_entries, 0);
	m.hash = hash;
	m.open = -1;
	m.support = app.platform ? app.platform.set_menu_bar(m.bar) : NONE;
	menus_changed(app);
}

<* Render this entity again whenever the menus change, as the kit's menu bar does to draw them. *>
fn void Cx.watch_menus(&self) {
	self.app.menus.watcher = self.entity;
	self.app.menus.watcher_generation = self.app.entities.slots[self.entity].generation;
}

fn void menus_changed(App* self) @private {
	Menus* m = &self.menus;
	if (!m.watcher_generation || m.watcher >= self.entities.slots.len()) return;
	entity::Slot* slot = &self.entities.slots[m.watcher];
	if (slot.live && slot.generation == m.watcher_generation) slot.dirty = true;
}

<*
 Open `items` as a context menu at `x`, `y` in the window, in logical pixels, or without them (or with a negative one)
 where the pointer is:
 the OS's on macOS and Windows, drawn by the kit's `MenuBar` elsewhere. Call it from a handler, such as
 `on_right_click`.
*>
fn void Cx.show_menu(&self, MenuItem[] items, float x = -1, float y = -1) {
	App* app = self.app;
	Menus* m = &app.menus;
	if (x < 0 || y < 0) {
		// not given
		x = app.window.pointer_x;
		y = app.window.pointer_y;
	}
	init_menus(app);
	m.context_arena.reset();
	m.context_entries.clear();
	m.context = copy_items(&m.context_arena, items, &m.context_entries, CONTEXT_MENU_IDS);
	m.context_x = x;
	m.context_y = y;
	Surface surface = app.window.surface;
	m.context_open = m.draw_context || !surface || !surface.show_menu(m.context, x, y);
	menus_changed(app);
}

<*
 Draw context menus with the kit's `MenuBar` on every platform, in the app's own look, instead of the OS's on macOS and
 Windows (`drawn` false goes back to those). Place a `MenuBar` in the window that opens them.
*>
fn void App.draw_context_menus(&self, bool drawn = true) => self.menus.draw_context = drawn;

<* As `App.draw_context_menus`, from a handler or render. *>
fn void Cx.draw_context_menus(&self, bool drawn = true) => self.app.draw_context_menus(drawn);

<* The App's menus: the menu bar and the open context menu, for a skin that draws them. *>
fn Menus* Cx.menus(&self) => &self.app.menus;

<* Send the message of the menu item with `id` and close the kit's menus, as `App.choose_menu` does. *>
fn void Cx.choose_menu(&self, ulong id) => self.app.choose_menu(id);

<* Send the message of the item with `id`, as the OS's menus do when one is chosen, and close the kit's menus. *>
fn void App.choose_menu(&self, ulong id) {
	Menus* m = &self.menus;
	List{MenuEntry}* entries = id > CONTEXT_MENU_IDS ? &m.context_entries : &m.bar_entries;
	ulong index = (id > CONTEXT_MENU_IDS ? id - CONTEXT_MENU_IDS : id) - 1;
	if (id && index < (ulong)entries.len()) {
		MenuItem* item = (*entries)[(sz)index].item;
		if (!item.disabled && item.on.envelope) queue(self, *item.on.envelope);
	}
	m.open = -1;
	m.context_open = false;
	menus_changed(self);
}

<* The id `choose_menu` takes for `item`, one of the App's copies of its menus; 0 when it sends no message. *>
fn ulong Menus.id_of(&self, MenuItem* item) => item.id;

// In App.key: the message of the enabled menu bar item whose chord was pressed, when the OS does not take the keys of
// its menus; null for none.
fn Envelope* menu_key(App* self, Event event) @private {
	Menus* m = &self.menus;
	if (event.kind != KEY_DOWN || m.support == NATIVE_KEYS) return null;
	KeyEvent key = { .key = event.key, .mods = event.mods, .down = true, .repeat = event.repeat };
	foreach (e : m.bar_entries) {
		if (e.has_chord && e.chord.matches(key) && !e.item.disabled && e.item.on.envelope) return e.item.on.envelope;
	}
	return null;
}

fn void init_menus(App* self) @private {
	Menus* m = &self.menus;
	if (m.bar_entries.allocator) return;
	m.bar_arena.init(self.allocator, 4096);
	m.context_arena.init(self.allocator, 4096);
	m.bar_entries.init(self.allocator);
	m.context_entries.init(self.allocator);
	m.open = -1;
}

fn void free_menus(App* self) @private {
	Menus* m = &self.menus;
	if (!m.bar_entries.allocator) return;
	m.bar_arena.free();
	m.context_arena.free();
	m.bar_entries.free();
	m.context_entries.free();
}

// A deep copy of `items` and their messages in `arena`, each item that sends a message listed in `entries`.
fn MenuItem[] copy_items(Allocator arena, MenuItem[] items, List{MenuEntry}* entries, ulong base) @private {
	MenuItem[] out = alloc::new_array(arena, MenuItem, items.len);
	foreach (i, item : items) {
		MenuItem* c = &out[i];
		*c = {
			.label = item.label.copy(arena),
			.keys = item.keys.copy(arena),
			.disabled = item.disabled,
			.checked = item.checked,
			.icon = item.icon
		};
		if (item.on.envelope) {
			Envelope e = *item.on.envelope;
			if (e.size) {
				void* msg = alloc::malloc(arena, e.size);
				mem::copy(msg, e.msg, e.size);
				e.msg = msg;
			}
			c.on = { .kind = item.on.kind, .envelope = alloc::new(arena, Envelope, e) };
		}
		c.items = copy_items(arena, item.items, entries, base);
		if (c.on.envelope) {
			MenuEntry entry = { .item = c };
			if (c.keys.len) {
				if (try chord = chord(c.keys)) {
					entry.chord = chord;
					entry.has_chord = true;
				}
			}
			entries.push(entry);
			c.id = base + (ulong)entries.len();
		}
	}
	return out;
}

fn ulong hash_items(ulong h, MenuItem[] items) @private {
	foreach (item : items) {
		h = hash_bytes(h, item.label);
		h = hash_bytes(h, item.keys);
		h = (h ^ (item.disabled ? 1ul : 2ul) ^ (item.checked ? 4ul : 8ul)) * 1099511628211;
		h = (h ^ item.icon.id ^ (ulong)(uptr)item.icon.svg.ptr) * 1099511628211;
		Envelope* e = item.on.envelope;
		if (e) {
			// the receiver and the handler, so a menu that sends to another entity is copied again
			h = (h ^ ((ulong)e.index << 32 | e.generation)) * 1099511628211;
			h = (h ^ (ulong)(uptr)e.deliver) * 1099511628211;
			if (e.size) h = hash_bytes(h, ((char*)e.msg)[:e.size]);
		}
		h = (h ^ (ulong)item.items.len) * 1099511628211;
		h = hash_items(h, item.items);
	}
	return h;
}

fn ulong hash_bytes(ulong h, char[] bytes) @private {
	foreach (b : bytes) h = (h ^ b) * 1099511628211;
	return (h ^ 0xff) * 1099511628211; // ends the string, so "ab" + "c" differs from "a" + "bc"
}
