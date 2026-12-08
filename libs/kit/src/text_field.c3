// A one-line text field, which draws its text, caret and selection itself in the look of its `TextLook`.
module qbui::kit;
import qbui, qbui::kit::headless, std::time;

<* What a key press does in a text field; see `kit::headless::TextAction`. *>
alias TextAction = headless::TextAction;

<* The action named `name` in any case, as key binding files write it; see `kit::headless::text_action_named`. *>
fn TextAction? text_action_named(String name) => headless::text_action_named(name);

<* Messages a text field sends itself. *>
alias TextFieldMsg = headless::TextFieldMsg;

<* How often the caret blinks on or off. *>
const Duration CARET_BLINK = headless::CARET_BLINK;

<* How many edits a text field can undo. *>
const sz UNDO_LIMIT = headless::UNDO_LIMIT;

<* The text and selection before an edit, kept for undo and redo. *>
alias TextSnapshot = headless::TextSnapshot;

<* A one-line text field; see `kit::headless::TextField`. *>
alias TextField = headless::TextField;

<* A text field holding `text`, with its default keymap; its memory comes from `allocator`. *>
fn TextField text_field(String text = "", String placeholder = "", float width = 0, Allocator allocator = mem) {
	return headless::text_field(text, placeholder, width, allocator);
}
