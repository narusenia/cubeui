// Dialogs: a panel in the middle of the window over a scrim that takes every press until the dialog closes.
module qbui::kit;
import qbui, qbui::kit::headless;

<*
 A modal dialog with `title` above the body, in a panel `width` logical pixels wide in the middle of the window. The
 rest of the window is dimmed and takes no presses while it shows; Escape sends the message of `on_close`, a handler
 from `cx.handler`. The app shows it while its state says so: `if (self.confirming) kit::@dialog(cx, "Delete?",
 cx.on_click(&Main.cancel)) { ... };`
*>
macro void @dialog(Cx* cx, String title, On on_close, float width = 360; @body()) {
	Theme* t = cx.theme();
	headless::@modal(cx, on_close, { .flex = COLUMN, .align = CENTER, .justify = CENTER, .bg = { 0, 0, 0, 96 } }) {
		cx.@div(
			{
				.flex = COLUMN,
				.w = width,
				.gap = t.space * 3,
				.p = t.space * 5,
				.bg = t.popover,
				.border = 1,
				.border_color = t.border,
				.rounded = t.radius.lg,
				.shadow = t.shadow,
			}
		) {
			cx.text(title, { .font_size = t.font_size.lg, .color = t.text });
			@body();
		};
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
}

<*
 A dialog that asks to confirm something: `confirm.title`, its message, and the buttons:
 `kit::confirm_dialog(cx, { .title = "Save changes?", .confirm = "Save", .discard = "Don't Save", .on_confirm = ... });`
*>
fn void confirm_dialog(Cx* cx, Confirm confirm) {
	Theme* t = cx.theme();
	@dialog(cx, confirm.title, confirm.on_cancel, width: confirm.width ?: 380) {
		if (confirm.message.len) cx.text(confirm.message, { .color = t.muted });
		cx.@div({ .flex = ROW, .align = CENTER, .gap = t.space * 2, .pt = t.space }) {
			if (confirm.discard.len) button(cx, confirm.discard, confirm.on_discard, DANGER);
			cx.box({ .grow = 1 });
			button(cx, confirm.cancel.len ? confirm.cancel : "Cancel", confirm.on_cancel, GHOST);
			button(cx, confirm.confirm.len ? confirm.confirm : "OK", confirm.on_confirm, PRIMARY);
		};
	};
}
