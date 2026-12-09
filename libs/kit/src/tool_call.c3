// A card for one call of an agent's tool: its name, a summary of its arguments, its state and how long it took, with
// details that open under it.
module qbui::kit;
import qbui, qbui::kit::headless, std::time;

<* Where a tool call stands. *>
enum ToolState {
	WAITING, // for the user's permission, or its turn
	RUNNING,
	DONE,
	FAILED,
}

<* What a tool call card shows in its header. *>
struct ToolCall {
	String name; // such as "read_file"
	String summary; // a short form of the arguments, such as a path; "" = none
	ToolState state;
	Duration took; // shown once it is done or failed; 0 = not shown
}

<*
 A card for `call`: a mark of its state (a clock while waiting, a spinner while running, a check when done, a cross
 when failed), its name, which shimmers while it runs, its summary and how long it took. Clicking the header, or
 Enter or Space on it, sends `toggle`; while `open`, the body shows under it, such as the arguments and the result, or
 buttons to allow or deny a waiting call. With `content`, the body's height moves as it opens (`headless::@collapse`).
*>
macro void @tool_call(Cx* cx, ToolCall call, bool open, On toggle, Measure* content = null; @body()) {
	Theme* t = cx.theme();
	cx.@div({ .flex = COLUMN, .border = 1, .border_color = t.border, .rounded = t.radius.md }) {
		Style header = {
			.flex = ROW,
			.align = CENTER,
			.gap = t.space * 2,
			.px = t.space * 3,
			.h = t.font_size.md * 2.2f,
			.rounded = t.radius.md,
			.border = 1,
			.border_color = { },
			.focused = { .border_color = t.focus },
			.hover = { .bg = t.hover },
			.cursor = POINTER,
		};
		headless::@button(cx, header, toggle) {
			switch (call.state) {
				case WAITING: cx.icon(Lucide.CLOCK, { .w = 14, .color = t.warning });
				case RUNNING: spinner(cx, 14);
				case DONE: cx.icon(Lucide.CIRCLE_CHECK, { .w = 14, .color = t.success });
				case FAILED: cx.icon(Lucide.CIRCLE_X, { .w = 14, .color = t.danger });
			}
			if (call.state == RUNNING) {
				shimmer(cx, call.name, { .nowrap = true });
			} else {
				cx.text(call.name, { .color = t.text, .nowrap = true });
			}
			cx.text(call.summary, { .color = t.muted, .font_size = t.font_size.sm, .nowrap = true, .grow = 1 });
			if (call.took && (call.state == DONE || call.state == FAILED)) {
				cx.textf(
					"%.1fs",
					(double)(long)call.took / (double)(long)time::SEC,
					style: { .color = t.muted, .font_size = t.font_size.sm, .nowrap = true }
				);
			}
			cx.icon(open ? Lucide.CHEVRON_DOWN : Lucide.CHEVRON_RIGHT, { .w = 14, .color = t.muted });
		};
		headless::@collapse(cx, open, content) {
			cx.box({ .h = 1, .bg = t.border });
			cx.@div({ .flex = COLUMN, .gap = t.space * 2, .p = t.space * 3 }) {
				@body();
			};
		};
	};
}
