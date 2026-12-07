// Word completion in the editor: a list under the primary caret of the words in the text that start as the word
// before it does.
module qbui::kit;
import qbui, qbui::entity, rope, std::math, std::collections::list;

<* Most words the completion list shows. *>
const sz COMPLETION_LIMIT = 20;

<* An item of an editor's completion list. *>
struct Completion {
	String label; // shown, and put in when `insert` is empty
	String detail; // muted after the label, such as a signature; empty = none
	String insert;
	Icon icon; // before the label, such as the kind of symbol; zero = none
}

<* Bytes on each side of the caret searched for words; the rest of a long text is left out. *>
const sz COMPLETION_REACH = 1 << 19;

<*
 Open the completion list of the word before the primary caret, or show it again for that word: the other words of
 the text near the caret that start with it, in the order they come. Closes it when there is no word or no match.
*>
fn void Editor.complete(&self) {
	close_completion(self);
	rope::Rope* r = &self.buffer.text;
	sz caret = self.selections[self.primary].caret;
	sz start = caret;
	while (start > 0 && is_word_byte(r.byte_at(start - 1))) start--;
	if (start == caret) return;

	@pool() {
		String prefix = r.copy(tmem, start, caret);
		sz from = math::max(caret - COMPLETION_REACH, (sz)0);
		sz to = math::min(caret + COMPLETION_REACH, r.len());
		String text = r.copy(tmem, from, to);
		sz i = 0;
		while (i < text.len && self.matches.len() < COMPLETION_LIMIT) {
			if (!is_word_byte(text[i])) {
				i++;
				continue;
			}
			sz end = i;
			while (end < text.len && is_word_byte(text[end])) end++;
			String word = text[i:end - i];
			// a word cut by the reach is a piece, and may end inside a character
			bool cut = (i == 0 && from > 0 && is_word_byte(
				r.byte_at(from - 1)
			)) || (end == text.len && to < r.len() && is_word_byte(r.byte_at(to)));
			if (!cut && word.len > prefix.len && word.starts_with(prefix) && !has_match(self, word)) {
				self.matches.push({ .label = word.copy(self.allocator) });
			}
			i = end;
		}
	};
	self.completing = self.matches.len() > 0;
	self.chosen = 0;
	self.completion_from = start;
}

<*
 Open the completion list with `items`, as the app's answer to `completion_asked`: choosing one replaces the text from
 `from` up to the primary caret, such as the word before it, with the item's `insert` or `label`. Empty items close it.
 @require from >= 0 && from <= self.selections[self.primary].caret
*>
fn void Editor.show_completions(&self, Completion[] items, sz from) {
	close_completion(self);
	foreach (item : items) {
		self.matches.push(
			{
				.label = item.label.copy(self.allocator),
				.detail = item.detail.copy(self.allocator),
				.insert = item.insert.copy(self.allocator),
				.icon = item.icon,
			}
		);
	}
	self.completing = self.matches.len() > 0;
	self.chosen = 0;
	self.completion_from = from;
}

<* Listen for an editor asking the app for completions, from a render: `kit::on_completion_asked(cx, h, on)`. *>
fn void on_completion_asked(
	Cx* cx,
	entity::Handle{Editor} handle,
	On on
) => cx.keep(&handle.get(cx)!!.completion_asked, on);

<*
 Put in the item at `index` of the completion list, in place of the text from where the list starts up to the caret,
 at every caret, and close the list.
*>
fn void Editor.accept(&self, Cx* cx, sz index) {
	if (!self.completing || index >= self.matches.len()) return;
	rope::Rope* r = &self.buffer.text;
	sz caret = self.selections[self.primary].caret;
	sz from = math::min(self.completion_from, caret);
	Completion* item = &self.matches[index];
	@pool() {
		String text = (item.insert.len ? item.insert : item.label).tcopy(); // the list is freed below
		String typed = r.copy(tmem, from, caret);
		close_completion(self);
		if (text.starts_with(typed)) {
			text = text[typed.len..]; // the rest goes after each caret, keeping what is selected
			foreach (&s : self.selections) s.anchor = s.caret;
		} else {
			foreach (&s : self.selections) s.anchor = math::max(s.caret - typed.len, (sz)0);
		}
		normalize(self);
		self.begin_edit();
		self.insert(text);
	};
	self.typing = false;
	cx.send(self.changed);
	reveal_primary(self, cx);
}

<* Close the completion list without putting in a word. *>
fn void Editor.dismiss_completion(&self, Cx* cx) => close_completion(self);

// Keys while the list is open: Up and Down choose, Enter and Tab put the word in, Escape closes; true when taken.
fn bool completion_key(Editor* self, Cx* cx, KeyEvent event) @private {
	if (event.mods.shift || event.mods.ctrl || event.mods.alt || event.mods.cmd) return false;
	sz count = self.matches.len();
	switch (event.key) {
		case UP: self.chosen = (self.chosen + count - 1) % count;
		case DOWN: self.chosen = (self.chosen + 1) % count;
		case ENTER:
		case TAB: self.accept(cx, self.chosen);
		case ESCAPE: close_completion(self);
		default: return false;
	}
	return true;
}

fn bool has_match(Editor* self, String word) @private {
	foreach (m : self.matches) if (m.label == word) return true;
	return false;
}

fn void close_completion(Editor* self) @private {
	foreach (m : self.matches) {
		m.label.free(self.allocator);
		m.detail.free(self.allocator);
		m.insert.free(self.allocator);
	}
	self.matches.clear();
	self.completing = false;
}

// The list, in a popup under the caret bar it is made in; above it near the bottom of the window.
fn void completion_popup(Editor* self, Cx* cx) @private {
	Theme* t = cx.theme();
	TextLook* look = &self.completion_look;
	Style list = {
		.min_w = 160,
		.py = t.space / 2,
		.bg = t.popover,
		.border = 1,
		.border_color = t.border,
		.rounded = t.radius.sm,
		.shadow = t.shadow,
	};
	if (look.own_box) list = look.box;
	list.flex = COLUMN;
	Color chosen = look_color(look.selection, t.selection);
	Color text = look_color(look.text, t.text);

	cx.@popup({ .side = BELOW, .gap = 2 }, list, cx.on_dismiss(&Editor.dismiss_completion)) {
		foreach (sz i, item : self.matches) {
			cx.@div(
				{
					.px = t.space * 2,
					.py = t.space / 2,
					.bg = i == self.chosen ? chosen : { },
					.hover = { .bg = i == self.chosen ? chosen : t.hover },
					.cursor = POINTER,
				},
				cx.on_click(&Editor.accept, i)
			) {
				cx.@div({ .flex = ROW, .gap = t.space * 2, .align = CENTER }) {
					if (!item.icon.is_empty()) cx.icon(item.icon, { .w = t.font_size.md, .color = t.muted });
					cx.text(item.label, { .color = text, .nowrap = true });
					if (item.detail.len) cx.text(
						item.detail,
						{ .color = t.muted, .font_size = t.font_size.sm, .nowrap = true }
					);
				};
			};
		}
	};
}
