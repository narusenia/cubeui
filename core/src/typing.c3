// Text input: typed and composed text for the focused entity, the caret the input method places its candidates by,
// and the clipboard.
module cubeui;
import cubeui::entity;

<*
 Queue a TEXT or COMPOSE event for the `text` method of the focused entity, delivered with the other messages on
 the next frame. True when one was queued.
*>
fn bool App.text(&self, Event event) {
	int index = self.focused_entity();
	if (index < 0) return false;
	entity::Slot* slot = &self.entities.slots[index];
	if (!slot.text) return false;

	TextEvent text = {
		.text = event.text.copy(&self.message_arena),
		.composing = event.kind == COMPOSE,
		.selection_start = event.selection_start,
		.selection_length = event.selection_length,
	};
	self.messages.push(
		{
			.index = (uint)index,
			.generation = slot.generation,
			.type = slot.value.type,
			.deliver = slot.text,
			.msg = alloc::clone(&self.message_arena, text),
		}
	);
	return true;
}

<*
 Turn the backend's text input on while the focused entity shows an element with `.text_caret`, with input method
 candidates by that element; off otherwise. The backend hears only of changes.
*>
fn void App.update_text_input(&self, Backend backend, Element* root) {
	int focused = self.focused_entity();
	Element* caret = focused < 0 || !root ? null : find_caret(root, (uint)focused);
	float[4] rect = caret ? { caret.rect.x, caret.rect.y, caret.rect.w, caret.rect.h } : { };
	bool on = caret != null;
	if (on == self.text_input && (!on || (float[<4>])rect == (float[<4>])self.text_caret)) return;
	self.text_input = on;
	self.text_caret = rect;
	backend.set_text_input(on, rect);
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
	if (self.backend) {
		self.backend.set_clipboard(text);
		return;
	}
	if (!self.clipboard) self.clipboard.init(self.allocator);
	self.clipboard.clear();
	self.clipboard.append(text);
}

<* The text on the clipboard, copied into `allocator`; empty when there is none. *>
fn String App.clipboard_text(&self, Allocator allocator) {
	if (self.backend) return self.backend.clipboard(allocator);
	return self.clipboard.str_view().copy(allocator);
}

<* Put `text` on the clipboard. *>
fn void Cx.copy(&self, String text) => self.app.set_clipboard(text);

<* The text on the clipboard, copied into `allocator`; empty when there is none. *>
fn String Cx.paste(&self, Allocator allocator) => self.app.clipboard_text(allocator);
