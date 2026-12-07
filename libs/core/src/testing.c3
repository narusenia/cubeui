// Driving an App without a window, as tests do: frames with their layout, and input as a backend would send it.
module qbui;
import qbui::entity;

<* The width `App.step` lays a window out at until a test gives one, in logical pixels. *>
const float STEP_WIDTH = 800;

<* The height `App.step` lays a window out at until a test gives one, in logical pixels. *>
const float STEP_HEIGHT = 600;

<*
 One frame without drawing, as a window draws it: deliver messages, render what changed and lay the root view out at
 `w` by `h` logical pixels (0: the size of the last step, at first STEP_WIDTH by STEP_HEIGHT), measuring text with
 the App's fonts. Views whose scroll regions or measured boxes the layout resized render and lay out again, so lists
 and wrapped text show what they would in a window.
*>
fn void App.step(&self, float w = 0, float h = 0) {
	Window* win = self.window;
	if (w > 0 && h > 0) win.step_size = { w, h };
	if (!win.step_size.x) win.step_size = { STEP_WIDTH, STEP_HEIGHT };
	// a few rounds at most: a view that resizes itself on every layout must not hang a test
	for (int round = 0; round < 4; round++) {
		self.frame();
		bool resized;
		@pool() {
			Element* root = self.root_tree();
			if (root) {
				layout(root, win.step_size.x, win.step_size.y, tmem, &self.fonts);
				resized = render_resized(self, root);
			}
		};
		if (!resized) return;
	}
}

<*
 Press and release the chord `keys` (such as "primary+shift+f", as `chord` reads it), then `step`. A string that is
 not a chord stops the app.
*>
fn void App.press(&self, String keys) {
	Chord c = chord(keys)!!;
	self.key({ .kind = KEY_DOWN, .key = c.key, .mods = c.mods });
	self.key({ .kind = KEY_UP, .key = c.key, .mods = c.mods });
	self.step();
}

<* Type `text` (UTF-8) into the focused element as one TEXT event, then `step`. *>
fn void App.type_text(&self, String text) {
	self.text({ .kind = TEXT, .text = text });
	self.step();
}

<*
 Press and release `button` at `x`, `y` (logical pixels from the window's top-left corner), then `step`. The tree must
 be laid out, as `step` does.
*>
fn void App.click(&self, float x, float y, uint button = LEFT_BUTTON) {
	self.pointer({ .kind = POINTER_DOWN, .x = x, .y = y, .button = button, .clicks = 1 });
	self.pointer({ .kind = POINTER_UP, .x = x, .y = y, .button = button });
	self.step();
}

<* Press and release `button` over the middle of element `e` of the laid-out tree, then `step`. *>
fn void App.click_element(&self, Element* e, uint button = LEFT_BUTTON) {
	self.click(e.rect.x + e.rect.w / 2, e.rect.y + e.rect.h / 2, button);
}

<* The first text element under `e`, depth first and popups included, whose text is `text`; null when none is. *>
fn Element* find_text(Element* e, String text) {
	if (!e) return null;
	if (e.text == text) return e;
	for (Element* c = e.first_child; c; c = c.next) {
		Element* found = find_text(c, text);
		if (found) return found;
	}
	return null;
}
