module qbui::stub @test;
import qbui, text, std::math;

// One backend for tests: a 200 x 100 window that hands out `events` one at a time, then QUIT, and records the
// cursors it is asked to show.
struct Stub (Platform, Surface) {
	Event[] events;
	int next;
	bool handed;
	Cursor[4] shown;
	int cursors;
	bool relative; // the last set_relative_pointer
	int relative_calls;
	ulong number; // the window id; 0 = 1
	Surface opens; // what open_window returns; null = this stub
	bool is_dark; // the system appearance
	Color cleared; // the clear color of the last draw
	char[64] title; // the last set_title, cut to 64 bytes
	sz title_len;
	bool edited;
	bool minimized;
	bool maximized;
	int draws;
	bool native_menus; // show_menu shows them, as macOS and Windows do
	int menus_shown;
}

fn bool Stub.next_event(&self, Event* event, long wait_ms) @dynamic {
	// look empty between events, so the loop gets to draw
	if (!wait_ms && self.handed) {
		self.handed = false;
		return false;
	}

	self.handed = true;
	*event = self.next < self.events.len ? self.events[self.next++] : { .kind = QUIT };
	return true;
}

fn Surface? Stub.open_window(&self, WindowOptions options) @dynamic => self.opens ?: (Surface)self;

fn void Stub.set_clipboard(&self, String text) @dynamic {
}

fn String Stub.clipboard(&self, Allocator allocator) @dynamic => "";

fn void Stub.wake(&self) @dynamic {
}

fn bool Stub.dark(&self) @dynamic => self.is_dark;

fn void Stub.close(&self) @dynamic {
}

fn ulong Stub.id(&self) @dynamic => self.number ?: 1;

fn float[<2>] Stub.size(&self) @dynamic => { 200, 100 };

fn float Stub.scale(&self) @dynamic => 1;

fn void Stub.draw(
	&self,
	Color clear,
	Quad[] quads,
	text::Atlas* glyphs,
	Images* images,
	ShaderSource[] shaders,
	ExternalTexture[] external_textures
) @dynamic {
	self.cleared = clear;
	self.draws++;
}

fn void Stub.set_window_area(&self, WindowAreaFn area, void* data) @dynamic {
}

fn void Stub.set_cursor(&self, Cursor cursor) @dynamic {
	if (self.cursors < self.shown.len) self.shown[self.cursors++] = cursor;
}

fn void Stub.set_relative_pointer(&self, bool on) @dynamic {
	self.relative = on;
	self.relative_calls++;
}

fn void Stub.set_redraw(&self, RedrawFn redraw, void* data) @dynamic {
}

fn void Stub.set_text_input(&self, bool on, float[4] caret) @dynamic {
}

fn MenuSupport Stub.set_menu_bar(&self, MenuItem[] menus) @dynamic => NONE;

fn bool Stub.show_menu(&self, MenuItem[] items, float x, float y) @dynamic {
	self.menus_shown++;
	return self.native_menus;
}

fn void Stub.set_title(&self, String title) @dynamic {
	self.title_len = math::min(title.len, self.title.len);
	self.title[:self.title_len] = title[:self.title_len];
}

fn void Stub.set_edited(&self, bool edited) @dynamic => self.edited = edited;

fn void Stub.minimize(&self) @dynamic => self.minimized = true;

fn void Stub.toggle_maximized(&self) @dynamic => self.maximized = !self.maximized;

fn String[] Stub.choose_files(&self, FileDialog dialog, Allocator allocator) @dynamic => { };
