// Dialogs: a panel in the middle of the window over a scrim that takes every press until the dialog closes.
module qbui::kit;
import qbui, qbui::kit::headless;

<* The styles of a dialog in the kit's look: the scrim over the window, the panel, and the title. *>
struct DialogLook {
	Style scrim; // over the whole window; it centers the panel
	Style panel; // its `w` is replaced by the dialog's width
	Style title;
}

<* Makes the look a dialog draws in from the theme; see `dialog_look`. *>
alias DialogLookOf = fn DialogLook(Theme* t);

<* The kit's dialog look: a dim scrim, and a raised panel with a border, a large radius and a shadow. *>
fn DialogLook dialog_look(Theme* t) {
	return {
		.scrim = { .flex = COLUMN, .align = CENTER, .justify = CENTER, .bg = { 0, 0, 0, 96 } },
		.panel = {
			.flex = COLUMN,
			.gap = t.space * 3,
			.p = t.space * 5,
			.bg = t.popover,
			.border = 1,
			.border_color = t.border,
			.rounded = t.radius.lg,
			.shadow = t.shadow,
		},
		.title = { .font_size = t.font_size.lg, .color = t.text },
	};
}

<*
 A modal dialog with `title` above the body, in a panel `width` logical pixels wide in the middle of the window, in
 `look_of` or `dialog_look` of the theme. The rest of the window is dimmed and takes no presses while it shows; Escape
 sends the message of `on_close`, and Enter that of `on_confirm`, handlers from `cx.handler` or `cx.on_click`. The app
 shows it while its state says so: `if (self.confirming) kit::@dialog(cx, "Delete?", cx.on_click(&Main.cancel)) { ...
 };`. A dialog of the app's own look uses `headless::@dialog_area`.
*>
macro void @dialog(
	Cx* cx,
	String title,
	On on_close,
	float width = 360,
	On on_confirm = { },
	DialogLookOf look_of = null; @body()
) {
	DialogLook look = look_of ? look_of(cx.theme()) : dialog_look(cx.theme());
	look.panel.w = width;
	headless::@dialog_area(cx, on_close, on_confirm, look.scrim, look.panel) {
		cx.text(title, look.title);
		@body();
	};
}

<* What `confirm_dialog` asks and the handlers of its buttons, from `cx.on_click` or `cx.handler`. *>
struct Confirm {
	String title;
	String message; // under the title; empty = none
	String confirm; // the primary button on the right; empty = "OK"
	String cancel; // empty = "Cancel"; Escape sends `on_cancel` too
	String discard; // a danger button on the far left, such as "Don't Save"; empty = none
	On on_confirm;
	On on_cancel;
	On on_discard;
	float width; // logical pixels; 0 = 380
	DialogLookOf look_of; // null = `dialog_look`
}

<*
 A dialog that asks to confirm something: `confirm.title`, its message, and the buttons; Enter confirms unless a
 focused button takes it:
 `kit::confirm_dialog(cx, { .title = "Save changes?", .confirm = "Save", .discard = "Don't Save", .on_confirm = ... });`
*>
fn void confirm_dialog(Cx* cx, Confirm confirm) {
	Theme* t = cx.theme();
	@dialog(cx, confirm.title, confirm.on_cancel, confirm.width ?: 380, confirm.on_confirm, confirm.look_of) {
		if (confirm.message.len) cx.text(confirm.message, { .color = t.muted });
		cx.@div({ .flex = ROW, .align = CENTER, .gap = t.space * 2, .pt = t.space }) {
			if (confirm.discard.len) button(cx, confirm.discard, confirm.on_discard, DANGER);
			cx.box({ .grow = 1 });
			button(cx, confirm.cancel.len ? confirm.cancel : "Cancel", confirm.on_cancel, GHOST);
			button(cx, confirm.confirm.len ? confirm.confirm : "OK", confirm.on_confirm, PRIMARY);
		};
	};
}
