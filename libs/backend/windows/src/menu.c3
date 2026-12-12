// Native menus: a menu bar in each window and context menus, as Win32 menus.
module qbui_windows @feat(WIN32);
import qbui, std::os::win32, qbui_windows::winapi;

<*
 Give every framed window, and those opened later, `menus` as its menu bar; the App takes the chords of their items.
 With only frameless windows, which have no room for a Win32 menu bar, the kit draws the menus in the window instead.
*>
fn MenuSupport Win32.set_menu_bar(&self, MenuItem[] menus) @dynamic {
	self.menus = menus;
	bool framed;
	foreach (w : self.windows) {
		attach_menu_bar(w);
		if (w.options.titlebar != NONE) framed = true;
	}
	return framed ? NATIVE : NONE;
}

<* Track `items` as a context menu at `x`, `y` in the window until one is chosen or it is dismissed. *>
fn bool Win32Window.show_menu(&self, MenuItem[] items, float x, float y) @dynamic {
	Win32_HMENU menu = winapi::create_popup_menu();
	defer winapi::destroy_menu(menu);
	append_items(menu, items, qbui::CONTEXT_MENU_IDS);
	Win32_POINT at = { (Win32_LONG)(x * self.pixel_scale), (Win32_LONG)(y * self.pixel_scale) };
	win32::clientToScreen(self.hwnd, &at);
	CInt chosen = (CInt)winapi::track_popup_menu(
		menu,
		winapi::TPM_RETURNCMD | winapi::TPM_RIGHTBUTTON,
		at.x,
		at.y,
		0,
		self.hwnd,
		null
	);
	if (chosen > 0) self.platform.push(
		{ .kind = MENU, .window = self.window_id, .menu = qbui::CONTEXT_MENU_IDS + (ulong)chosen }
	);
	return true;
}

// Set the platform's menu bar on `w`, unless it is frameless, freeing the one it had; no menus take it away.
fn void attach_menu_bar(Win32Window* w) @private {
	if (w.options.titlebar == NONE) return;
	Win32_HMENU old = winapi::get_menu(w.hwnd);
	if (!w.platform.menus.len) {
		if (!old) return;
		winapi::set_menu(w.hwnd, null);
		winapi::destroy_menu(old);
		winapi::draw_menu_bar(w.hwnd);
		return;
	}
	Win32_HMENU bar = winapi::create_menu();
	foreach (&menu : w.platform.menus) {
		Win32_HMENU popup = winapi::create_popup_menu();
		append_items(popup, menu.items, 0);
		@pool() {
			winapi::append_menu_w(bar, winapi::MF_POPUP, (uptr)popup, (Win32_LPCWSTR)label_of(menu.label)
				.to_temp_wstring()!!);
		};
	}
	winapi::set_menu(w.hwnd, bar);
	if (old) winapi::destroy_menu(old);
	winapi::draw_menu_bar(w.hwnd);
}

// Append `items` to `menu`; command ids are the items' ids less `base`, which must fit 16 bits.
fn void append_items(Win32_HMENU menu, MenuItem[] items, ulong base) @private {
	foreach (&item : items) {
		if (!item.label.len && !item.items.len) {
			winapi::append_menu_w(menu, winapi::MF_SEPARATOR, 0, null);
			continue;
		}
		Win32_UINT flags = item.disabled ? winapi::MF_GRAYED : winapi::MF_STRING;
		if (item.checked) flags |= winapi::MF_CHECKED;
		uptr id = item.id ? (uptr)(item.id - base) : 0;
		if (item.items.len) {
			Win32_HMENU sub = winapi::create_popup_menu();
			append_items(sub, item.items, base);
			flags |= winapi::MF_POPUP;
			id = (uptr)sub;
		}
		@pool() {
			// the chord shows after a tab, right-aligned by Windows
			String label = label_of(item.label);
			String text = item.keys.len ? string::tformat("%s\t%s", label, chord_label(item.keys)) : label;
			winapi::append_menu_w(menu, flags, id, (Win32_LPCWSTR)text.to_temp_wstring()!!);
		};
	}
}

<*
 A label as Windows menus show it as written: '&' marks the next letter there, and "&&" shows one. In the temp
 allocator.
*>
fn String label_of(String label) => label.treplace("&", "&&");

<* A chord as Windows menus show it: "primary+shift+z" as "Ctrl+Shift+Z", in any case. In the temp allocator. *>
fn String chord_label(String keys) {
	DString out;
	out.tinit();
	foreach (part : keys.tsplit("+")) {
		if (!part.len) continue; // around the '+' key, added at the end
		if (out.len()) out.append_char('+');
		switch (part.to_lower_tcopy()) {
			case "primary":
			case "ctrl": out.append("Ctrl");
			case "shift": out.append("Shift");
			case "alt":
			case "option": out.append("Alt");
			case "cmd": out.append("Win");
			default:
				out.append(part.len == 1 ? part.to_upper_tcopy() : part);
		}
	}
	if (keys.ends_with("+")) out.append(out.len() ? "++" : "+");
	return out.str_view();
}
