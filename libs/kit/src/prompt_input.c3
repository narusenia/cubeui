// A prompt input, as an agent's chat has under its transcript: a field that grows with its lines, a send button that
// turns into a stop button while a reply runs, and files dropped on it shown as chips.
module qbui::kit;
import qbui, qbui::entity, qbui::keymap, std::math, std::collections::list;

<*
 A field to write a prompt in, built on the editor (its input method, editing keys and undo): Enter sends and
 Shift+Enter starts a new line, except while an input method composes. It grows with its lines up to `max_lines`, then
 scrolls. Files dropped on it are kept as attachments, shown as chips with a button that removes them. While the app
 sets `running`, the send button is a stop button. Make one with `prompt_input`, create it as an entity and place it
 with `cx.view(handle)`. On a send, read `sent` and `sent_attachments` in the `on_submit` handler.
*>
struct PromptInput {
	entity::Handle{Editor} editor;
	String placeholder; // shown while the field is empty; owned
	int max_lines;
	bool running; // set by the app while a reply runs: the button stops it, and Enter does not send
	List{String} attachments; // paths of files dropped on it, owned
	String sent; // the text of the last send, owned; empty before one
	List{String} sent_attachments; // the attachments of the last send, owned
	Kept submitted; // see `on_submit`
	Kept stopped; // see `on_stop`
}

<* Send the message of `on` when the user sends a prompt; read `sent` and `sent_attachments` in the handler. *>
fn void entity::Handle{PromptInput}.on_submit(self, Cx* cx, On on) => cx.keep(&self.peek(cx)!!.submitted, on);

<* Send the message of `on` when the user presses the stop button while the app runs a reply. *>
fn void entity::Handle{PromptInput}.on_stop(self, Cx* cx, On on) => cx.keep(&self.peek(cx)!!.stopped, on);

<* A prompt input with its editor created in `app`, showing `placeholder` while empty, `max_lines` tall at most. *>
fn PromptInput prompt_input(App* app, String placeholder = "", int max_lines = 8) {
	Editor e = editor();
	e.hide_line_numbers = true;
	e.look.own_box = true; // the prompt draws the box around the editor and its buttons
	e.keymap.unbind(qbui::chord("enter")!!); // sends, from the prompt's own key handler
	e.keymap.bind("shift+enter", NEWLINE)!!;
	PromptInput p = { .editor = entity::create(app, e), .placeholder = placeholder.copy(mem), .max_lines = max_lines };
	p.attachments.init(mem);
	p.sent_attachments.init(mem);
	return p;
}

fn void free_paths(List{String}* paths) @private {
	foreach (p : *paths) p.free(mem);
	paths.clear();
}

<* Free its strings and messages. The editor goes with the App. *>
fn void PromptInput.free(&self) {
	self.placeholder.free(mem);
	self.sent.free(mem);
	free_paths(&self.attachments);
	self.attachments.free();
	free_paths(&self.sent_attachments);
	self.sent_attachments.free();
	self.submitted.free();
	self.stopped.free();
}

<* Add the file at `path` to the attachments; it keeps a copy. *>
fn void PromptInput.attach(&self, String path) => self.attachments.push(path.copy(mem));

<* Add files dropped on the prompt to its attachments. *>
fn void PromptInput.drop_files(&self, Cx* cx, Paths dropped) {
	foreach (path : dropped.paths) self.attach(path);
}

<* Remove attachment `index`, as its chip's button does. *>
fn void PromptInput.remove_attachment(&self, Cx* cx, int index) {
	self.attachments[index].free(mem);
	self.attachments.remove_at(index);
}

<*
 Send the prompt, as Enter and the send button do: unless a reply runs or there is neither text nor an attachment, it
 moves the text and the attachments to `sent` and `sent_attachments`, empties the field and sends `on_submit`.
*>
fn void PromptInput.submit(&self, Cx* cx) {
	Editor* e = self.editor.get(cx)!!;
	@pool() {
		String text = e.text(tmem);
		if (self.running || (!text.trim().len && !self.attachments.len())) return cx.skip_render();
		self.sent.free(mem);
		self.sent = text.copy(mem);
	};
	free_paths(&self.sent_attachments);
	foreach (path : self.attachments) self.sent_attachments.push(path);
	self.attachments.clear(); // moved
	e.set_text("");
	self.editor.notify(cx);
	cx.send(self.submitted);
}

<* Ask the app to stop the reply, as the stop button does. *>
fn void PromptInput.stop(&self, Cx* cx) => cx.send(self.stopped);

<* Give the focus to the field, as a press on the prompt's box does. *>
fn void PromptInput.focus_field(&self, Cx* cx) => cx.focus(self.editor);

// The last part of a path: its file's name.
fn String file_name(String path) @private {
	sz at = path.len;
	while (at > 0 && path[at - 1] != '/' && path[at - 1] != '\\') at--;
	return path[at..];
}

fn void PromptInput.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	Editor* e = self.editor.get(cx)!!; // renders again as the text changes, to grow with it
	float row = e.row_height ?: t.font_size.md * 1.4f;
	sz lines = e.buffer.text.line_count();
	float content = e.rows.len() == lines && e.row_height ? e.rows.top(lines) : (float)lines * row;
	float h = math::clamp(content, row, row * self.max_lines);
	bool empty = !e.buffer.text.len() && !e.composition.len();
	Style box = {
		.flex = COLUMN,
		.gap = t.space * 2,
		.p = t.space * 2,
		.bg = t.surface,
		.border = 1,
		.border_color = t.border,
		.rounded = t.radius.lg,
		.drop_over = { .border_color = t.focus },
	};
	cx.@div(
		box,
		cx.on_key("enter", &PromptInput.submit),
		cx.on_drop(&PromptInput.drop_files),
		cx.on_click(&PromptInput.focus_field)
	) {
		if (self.attachments.len()) {
			cx.@div({ .flex = ROW, .wrap = true, .gap = t.space }) {
				foreach (i, path : self.attachments) {
					Style chip = {
						.flex = ROW,
						.align = CENTER,
						.gap = t.space,
						.pl = t.space * 2,
						.h = t.font_size.md * 1.8f,
						.rounded = t.radius.md,
						.bg = t.hover,
					};
					cx.@div(chip) {
						cx.icon(Lucide.FILE, { .w = 14, .color = t.muted });
						cx.text(file_name(path), { .font_size = t.font_size.sm, .color = t.text, .nowrap = true });
						icon_button(
							cx,
							qbui::icon(Lucide.CIRCLE_X),
							cx.on_click(&PromptInput.remove_attachment, (int)i)
						);
					};
				}
			};
		}
		cx.@div({ .flex = ROW, .align = END, .gap = t.space * 2 }) {
			cx.@div({ .flex = COLUMN, .grow = 1, .h = h }) {
				if (empty && self.placeholder.len) {
					// takes no room: the editor lies over it
					cx.text(self.placeholder, { .overlay = true, .color = t.muted, .nowrap = true });
				}
				cx.view(self.editor);
			};
			if (self.running) {
				icon_button(cx, qbui::icon(Lucide.SQUARE), cx.on_click(&PromptInput.stop), DEFAULT, tip: "Stop");
			} else {
				icon_button(
					cx,
					qbui::icon(Lucide.ARROW_UP),
					cx.on_click(&PromptInput.submit),
					PRIMARY,
					empty && !self.attachments.len(),
					"Send"
				);
			}
		};
	};
}
