// Closing windows the app may refuse, and the window title with its mark for unsaved changes.
module qbui;

<*
 The window of this view: the one it is the root of, or else the window of the event being handled. For the root view
 of a window, or a handler of an element in it.
*>
fn Window* Cx.window(&self) {
	uint generation = self.app.entities.slots[self.entity].generation; // a released root's slot may hold another view
	foreach (w : self.app.windows) if (w.root_generation == generation && w.root_index == self.entity) return w;
	return self.app.window;
}

<*
 While `when` holds and `on` has a message, a request to close the window, from its close button or from quitting the
 app, sends it instead of closing; the handler then calls `cx.close_window()` or leaves the window open. Otherwise the
 window closes again. Call it on each render, from the window's root view:
 `cx.guard_close(cx.handler(&Main.ask_close), when: self.modified);`.
*>
fn void Cx.guard_close(&self, On on, bool when = true) {
	Window* w = self.window();
	free_guard(w);
	if (!when || !on.envelope) return;
	Envelope e = *on.envelope;
	e.next = null;
	if (e.size) {
		void* msg = alloc::malloc(self.app.allocator, e.size);
		mem::copy(msg, e.msg, e.size);
		e.msg = msg;
	}
	w.close_guard = e;
}

<* Close the window once this frame is drawn, guarded or not. *>
fn void Cx.close_window(&self) => self.window().close_asked = true;

<* Minimize the window, as a title bar of the app's own draws its button. *>
fn void Cx.minimize_window(&self) {
	Window* w = self.window();
	if (w.surface) w.surface.minimize();
}

<* Maximize the window, or restore it when it is, as a title bar of the app's own draws its button. *>
fn void Cx.toggle_maximized(&self) {
	Window* w = self.window();
	if (w.surface) w.surface.toggle_maximized();
}

<* Show `title` in the window's title bar. *>
fn void Cx.set_title(&self, String title) {
	Window* w = self.window();
	if (w.title.ptr && w.title == title) return;
	if (w.title.ptr) w.title.free(self.app.allocator);
	w.title = title.copy(self.app.allocator);
	if (w.surface) w.surface.set_title(title);
}

<* Mark the window as holding unsaved changes, or not, as the OS shows it. *>
fn void Cx.set_edited(&self, bool edited) {
	Window* w = self.window();
	if (w.edited == edited) return;
	w.edited = edited;
	if (w.surface) w.surface.set_edited(edited);
}

// A close request from the OS: the guard's message, or closing.
// Whether the window has a guard whose entity still lives to answer it.
fn bool guarded(App* self, Window* w) @private {
	Envelope* e = &w.close_guard;
	if (!e.deliver || e.index >= self.entities.slots.len()) return false;
	entity::Slot* slot = &self.entities.slots[e.index];
	return slot.live && slot.generation == e.generation;
}

<*
 Ask to close window `w` (the current window when null) as its close button does: a guard set with `cx.guard_close`
 gets its message, otherwise the window closes. For tests and commands that close a window.
*>
fn void App.request_close(&self, Window* w = null) => ask_close(self, w ?: self.window);

<*
 Ask to close this window as its close button does, from a handler such as a title bar's close button: a guard set
 with `cx.guard_close` gets its message, otherwise the window closes once this frame is drawn.
*>
fn void Cx.request_close(&self) {
	Window* w = self.window();
	if (!guarded(self.app, w)) {
		w.close_asked = true; // not at once: the handler's view may be the window's root
		return;
	}
	queue(self.app, w.close_guard);
	w.redraw = true;
}

fn void ask_close(App* self, Window* w) @private {
	if (!guarded(self, w)) {
		self.close_window(w); // the App's first window stays
		return;
	}
	queue(self, w.close_guard);
	w.redraw = true;
}

// Quitting the app: close the windows without a guard and ask the others; false when none was asked, so run ends.
fn bool guard_quit(App* self) @private {
	bool asked = false;
	foreach (w : self.windows) {
		if (!w.surface) continue;
		if (guarded(self, w)) {
			ask_close(self, w);
			asked = true;
		} else {
			w.close_asked = true;
		}
	}
	if (asked) close_asked_windows(self);
	return asked;
}

// Close the windows that `Cx.close_window` asked to close.
fn void close_asked_windows(App* self) @private {
	for (sz i = 0; i < self.windows.len();) {
		Window* w = self.windows[i];
		if (!w.close_asked) {
			i++;
			continue;
		}
		w.close_asked = false;
		sz before = self.windows.len();
		self.close_window(w);
		if (self.windows.len() == before) i++; // the first window stays
	}
}

fn void free_guard(Window* w) @private {
	if (w.close_guard.size) alloc::free(w.app.allocator, w.close_guard.msg);
	w.close_guard = { };
}

// What a window held for closing and its title, when it closes.
fn void free_window_state(Window* w) @private {
	free_guard(w);
	if (w.title.ptr) w.title.free(w.app.allocator);
	w.title = { };
	w.edited = false;
}
