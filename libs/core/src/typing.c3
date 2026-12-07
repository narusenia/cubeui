// Text input: typed and composed text for the focused entity, the caret the input method places its candidates by,
// and the clipboard.
module qbui;
import qbui::entity;

<*
 Queue a TEXT or COMPOSE event for the `on_text` handlers from the focused element up; the first one gets it, and the
 next only when it calls `cx.propagate()`. True when one was queued.
*>
fn bool App.text(&self, Event event) {
	Element* root = self.root_tree();
	Element* start = keys_start(root, self.focused_element(root));
	TextEvent text = {
		.text = event.text.copy(&self.message_arena),
		.composing = event.kind == COMPOSE,
		.selection_start = event.selection_start,
		.selection_length = event.selection_length,
	};
	Chain chain = { .arena = &self.message_arena };
	for (Element* e = start; e; e = e.parent) {
		if (e.on && e.on.text) chain.add(e.on.text.envelope(&self.message_arena, &text));
	}
	if (!chain.first) return false;
	self.messages.push(*chain.first);
	return true;
}

<*
 Turn the backend's text input on while the focused entity shows an element with `.text_caret`, with input method
 candidates by that element; off otherwise. The backend hears only of changes.
*>
fn void update_text_input(App* self, Element* root) @private {
	int focused = self.focused_entity();
	Element* caret = focused < 0 || !root ? null : find_caret(root, (uint)focused);
	float[4] rect = caret ? { caret.rect.x, caret.rect.y, caret.rect.w, caret.rect.h } : { };
	bool on = caret != null;
	if (on == self.window.text_input && (!on || (float[<4>])rect == (float[<4>])self.window.text_caret)) return;
	self.window.text_input = on;
	self.window.text_caret = rect;
	if (self.window.surface) self.window.surface.set_text_input(on, rect);
}

fn Element* find_caret(Element* e, uint entity) @private {
	if (e.style.text_caret && e.entity == entity) return e;
	for (Element* c = e.first_child; c; c = c.next) {
		Element* found = find_caret(c, entity);
		if (found) return found;
	}
	return null;
}

<* Put `text` on the clipboard: the system's while the app runs, else one the App keeps, as in tests. *>
fn void App.set_clipboard(&self, String text) {
	if (self.platform) {
		self.platform.set_clipboard(text);
		return;
	}
	if (!self.clipboard) self.clipboard.init(self.allocator);
	self.clipboard.clear();
	self.clipboard.append(text);
}

<* The text on the clipboard, copied into `allocator`; empty when there is none. *>
fn String App.clipboard_text(&self, Allocator allocator) {
	if (self.platform) return self.platform.clipboard(allocator);
	return self.clipboard.str_view().copy(allocator);
}

<* Put `text` on the clipboard. *>
fn void Cx.copy(&self, String text) => self.app.set_clipboard(text);

<* The text on the clipboard, copied into `allocator`; empty when there is none. *>
fn String Cx.paste(&self, Allocator allocator) => self.app.clipboard_text(allocator);
