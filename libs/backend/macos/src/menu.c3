// Native menus: the menu bar under the application menu, and context menus, as NSMenu.
module qbui_macos;
import qbui, std::os::darwin::objc, std::os::macos, std::collections::list;

<*
 Show `menus` after the application menu. The App takes the chords of their items, so the focused element gets them
 first, as an Edit menu's Copy in a text field; the menu bar takes those of the application menu.
*>
fn MenuSupport Mac.set_menu_bar(&self, MenuItem[] menus) @dynamic {
	void* pool = objc::pool_push();
	defer objc::pool_pop(pool);
	ObjId bar = main_menu();
	foreach (&menu : menus) {
		ObjId item = objc::@class("NSMenuItem").send(ObjId, "new").send(ObjId, "autorelease");
		item.send_void("setSubmenu:", build_menu(menu.label, menu.items));
		bar.send_void("addItem:", item);
	}
	self.app.send_void("setMainMenu:", bar);
	self.menu_chords.clear();
	add_menu_chords(&self.menu_chords, menus);
	return NATIVE;
}

// The chords of the items in `items` and their submenus that send a message.
fn void add_menu_chords(List{Chord}* chords, MenuItem[] items) @private {
	foreach (&item : items) {
		if (item.id && item.keys.len) {
			if (try c = qbui::chord(item.keys)) chords.push(c);
		}
		add_menu_chords(chords, item.items);
	}
}

// Whether the key event `e` presses one of `chords`.
fn bool is_menu_chord(Chord[] chords, ObjId e) @private {
	KeyEvent key = { .key = key_of(e), .mods = modifiers(e.send(ulong, "modifierFlags")), .down = true };
	foreach (c : chords) if (c.matches(key)) return true;
	return false;
}

<* Pop `items` up at `x`, `y` in the view; AppKit runs the menu until an item is chosen or it is dismissed. *>
fn bool MacWindow.show_menu(&self, MenuItem[] items, float x, float y) @dynamic {
	void* pool = objc::pool_push();
	defer objc::pool_pop(pool);
	ObjId menu = build_menu("", items);
	menu.send_void("popUpMenuPositioningItem:atLocation:inView:", (ObjId)null, (NSPoint) { x, y }, self.view);
	return true;
}

// The target of every menu item that sends a message: the item's tag is its id.
fn void menu_chosen(ObjId self, ObjSel cmd, ObjId sender) @private {
	if (platform) platform.push({ .kind = MENU, .menu = (ulong)sender.send(long, "tag") });
}

fn ObjId menu_target() @private {
	static ObjId target;
	if (!target) {
		ObjClass c = objc::nsobject().new_subclass("QbuiMenuTarget");
		c.add_method("menuChosen:", &menu_chosen, "v@:@");
		objc::register_new_subclass(c);
		target = objc::@class("QbuiMenuTarget").send(ObjId, "new");
	}
	return target;
}

// An NSMenu titled `title` holding `items`, enabled as they say.
fn ObjId build_menu(String title, MenuItem[] items) @private {
	ObjId menu = objc::@class("NSMenu").alloc().send(ObjId, "initWithTitle:", nsstring(title))
		.send(ObjId, "autorelease");
	menu.send_void("setAutoenablesItems:", false);
	foreach (&item : items) menu.send_void("addItem:", build_item(item));
	return menu;
}

// The key equivalent AppKit menus take for `key`: the character it types, or AppKit's character for a key that types
// none; 0 for keys menus cannot take.
fn Char32 key_equivalent(Key key) @private {
	switch (key) {
		case Key.UP: return 0xF700;  // NSUpArrowFunctionKey and on
		case Key.DOWN: return 0xF701;
		case Key.LEFT: return 0xF702;
		case Key.RIGHT: return 0xF703;
		case Key.INSERT: return 0xF727;
		case Key.DELETE: return 0xF728;  // forward delete
		case Key.HOME: return 0xF729;
		case Key.END: return 0xF72B;
		case Key.PAGE_UP: return 0xF72C;
		case Key.PAGE_DOWN: return 0xF72D;
		case Key.BACKSPACE: return 0x08;
		case Key.TAB: return 0x09;
		case Key.ENTER: return 0x0D;
		case Key.ESCAPE: return 0x1B;
	}
	if (key >= Key.F1 && key <= Key.F12) return 0xF704 + (Char32)(key - Key.F1);
	return key >= 0x20 && key < 0x7f ? (Char32)key : 0;
}

fn ObjId build_item(MenuItem* item) @private {
	if (!item.label.len && !item.items.len) return objc::@class("NSMenuItem").send(ObjId, "separatorItem");

	char[4] key;
	sz key_len = 0;
	ulong mask = 0;
	if (item.keys.len) {
		if (try c = qbui::chord(item.keys)) {
			Char32 equivalent = key_equivalent(c.key);
			if (equivalent) {
				key_len = conv::char32_to_utf8(equivalent, &key) ?? 0;
				if (c.mods.cmd) mask |= NSEventModifierFlags.COMMAND;
				if (c.mods.shift) mask |= NSEventModifierFlags.SHIFT;
				if (c.mods.alt) mask |= NSEventModifierFlags.OPTION;
				if (c.mods.ctrl) mask |= NSEventModifierFlags.CONTROL;
			}
		}
	}
	ObjSel action = item.id ? objc::sel_registerName("menuChosen:") : (ObjSel)null;
	ObjId made = objc::@class("NSMenuItem").alloc()
		.send(
			ObjId,
			"initWithTitle:action:keyEquivalent:",
			nsstring(item.label),
			action,
			nsstring((String)key[:key_len])
		);
	made = made.send(ObjId, "autorelease");
	made.send_void("setKeyEquivalentModifierMask:", mask);
	if (item.id) {
		made.send_void("setTarget:", menu_target());
		made.send_void("setTag:", (long)item.id);
	}
	made.send_void("setEnabled:", !item.disabled);
	if (item.checked) made.send_void("setState:", (long)1); // NSControlStateValueOn
	if (item.items.len) made.send_void("setSubmenu:", build_menu(item.label, item.items));
	return made;
}
