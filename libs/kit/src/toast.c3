// Toasts in the kit's look: a raised card per toast with an icon for its kind, a title, a description and buttons.
module qbui::kit;
import qbui, qbui::entity, qbui::kit::headless, std::time;

<* How long a toast shows before it goes, unless the toast or the toaster says otherwise. *>
const Duration TOAST_DURATION = headless::TOAST_DURATION;

<* A toast's or a toaster's duration that keeps toasts until they are dismissed. *>
const Duration TOAST_FOREVER = headless::TOAST_FOREVER;

<* The kit's stack: at the bottom right, 356 wide, three toasts, stacked until the pointer comes over it. *>
const ToastStack TOAST_STACK = headless::TOAST_STACK;

<* Toasts in a corner of the window; see `kit::headless::Toaster`. *>
alias Toaster = headless::Toaster;

<* A toast and what it shows; see `kit::headless::Toast`. *>
alias Toast = headless::Toast;

<* What a toast tells, which gives it its icon and color. *>
alias ToastKind = headless::ToastKind;

<* How the stack is laid out. *>
alias ToastStack = headless::ToastStack;

<* Where the stack goes in the window. *>
alias ToastPosition = headless::ToastPosition;

<* A toaster without toasts, whose toasts stay `duration` (TOAST_FOREVER: until dismissed); free it with `free`. *>
fn Toaster toaster(
	Duration duration = TOAST_DURATION,
	Allocator allocator = mem
) => headless::toaster(duration, allocator);

<*
 Show a toast in the toaster `handle` from a handler or a render; returns its id. `duration` 0 takes the toaster's,
 TOAST_FOREVER keeps it until dismissed, and a LOADING toast stays until `update_toast` gives it another kind. `action`
 is the label of a button that sends the message of `on_action` (from `cx.on_click`) and dismisses the toast; `custom`
 marks a toast that a body of `@toasts` draws itself. The strings are copied.
 `kit::toast(cx, self.toaster, "Saved", description: "main.c3", kind: SUCCESS);`
*>
fn ulong toast(
	Cx* cx,
	entity::Handle{Toaster} handle,
	String title,
	String description = "",
	ToastKind kind = DEFAULT,
	Duration duration = (Duration)0,
	String action = "",
	On on_action = { },
	Icon icon = { },
	ulong custom = 0
) {
	return headless::add_toast(
		cx,
		handle,
		{
			.kind = kind,
			.title = title,
			.description = description,
			.duration = duration,
			.action = action,
			.on_action = on_action,
			.icon = icon,
			.custom = custom
		}
	);
}

<*
 Give the toast `id` new content, as `toast` takes it, keeping its place and starting its duration again:
 `kit::update_toast(cx, self.toaster, id, "Built", kind: SUCCESS);` after a LOADING toast. One that went is ignored.
*>
fn void update_toast(
	Cx* cx,
	entity::Handle{Toaster} handle,
	ulong id,
	String title,
	String description = "",
	ToastKind kind = DEFAULT,
	Duration duration = (Duration)0,
	String action = "",
	On on_action = { },
	Icon icon = { },
	ulong custom = 0
) {
	headless::update_toast(
		cx,
		handle,
		id,
		{
			.kind = kind,
			.title = title,
			.description = description,
			.duration = duration,
			.action = action,
			.on_action = on_action,
			.icon = icon,
			.custom = custom
		}
	);
}

<* Send the toast `id` away; one that went is ignored. *>
fn void dismiss_toast(Cx* cx, entity::Handle{Toaster} handle, ulong id) => headless::dismiss_toast(cx, handle, id);

<* Send every toast of `handle` away. *>
fn void dismiss_toasts(Cx* cx, entity::Handle{Toaster} handle) => headless::dismiss_toasts(cx, handle);

<* How `toast_card` draws a toast. *>
struct ToastLook {
	Style card; // the toast's element holds it
	Style icon; // its size; the color is the kind's
	Icon[6] icons; // by ToastKind's ordinal; zero = none
	Color[6] colors; // of the icon, by ToastKind's ordinal
	Style title;
	Style description;
	Style action; // the action button
	Style action_text;
	Style close_button;
	Style close_icon;
	Icon close;
	bool closable; // a close button on every toast
}

<* Makes a toast's look from the theme, on each render. *>
alias ToastLookOf = fn ToastLook(Theme* theme);

<*
 The kit's look of a toast, like Sonner's: a card on the popover color with a border, rounded corners and the shadow,
 an icon in the color of its kind (none for DEFAULT), the title over a muted description, a small primary action
 button and a close button.
*>
fn ToastLook toast_look(Theme* t) {
	return {
		.card = {
			.flex = ROW,
			.align = CENTER,
			.gap = t.space * 2.5f,
			.p = t.space * 3.5f,
			.bg = t.popover,
			.border = 1,
			.border_color = t.border,
			.rounded = t.radius.lg,
			.shadow = t.shadow,
		},
		.icon = { .w = 18 },
		.icons = {
			{ },
			qbui::icon(Lucide.CIRCLE_CHECK),
			qbui::icon(Lucide.INFO),
			qbui::icon(Lucide.TRIANGLE_ALERT),
			qbui::icon(Lucide.CIRCLE_X),
			qbui::icon(Lucide.REFRESH_CW),
		},
		.colors = { t.text, t.success, t.primary, t.warning, t.danger, t.muted },
		.title = { .color = t.text, .font_size = t.font_size.md },
		.description = { .color = t.muted, .font_size = t.font_size.sm },
		.action = {
			.px = t.space * 2,
			.py = t.space,
			.rounded = t.radius.md,
			.bg = t.primary,
			.hover = { .bg = t.primary.alpha(220) },
			.focused = { .border_color = t.focus },
			.cursor = POINTER,
		},
		.action_text = { .color = t.on_primary, .font_size = t.font_size.sm, .nowrap = true },
		.close_button = {
			.w = 20,
			.h = 20,
			.align = CENTER,
			.justify = CENTER,
			.rounded = t.radius.sm,
			.hover = { .bg = t.hover },
			.focused = { .border_color = t.focus },
			.cursor = POINTER,
		},
		.close_icon = { .w = 12, .color = t.muted },
		.close = qbui::icon(Lucide.X),
		.closable = true,
	};
}

<*
 Draw `toast` of the toaster `handle` in `look`: the default content, for the body of `@toasts` to draw the toasts it
 does not draw itself.
*>
fn void toast_card(Cx* cx, entity::Handle{Toaster} handle, Toast* toast, ToastLook look) {
	Style card = look.card;
	card.grow = 1;
	cx.@div(card) {
		Icon icon = toast.icon.is_empty() ? look.icons[toast.kind.ordinal] : toast.icon;
		if (!icon.is_empty()) {
			Style icon_style = look.icon;
			icon_style.color = look.colors[toast.kind.ordinal];
			cx.icon(icon, icon_style);
		}
		cx.@div({ .flex = COLUMN, .grow = 1, .gap = 2 }) {
			cx.text(toast.title, look.title);
			if (toast.description.len) cx.text(toast.description, look.description);
		};
		if (toast.action.len) {
			headless::@button(cx, look.action, cx.on_click(handle, (headless::ToastMsg) { toast.id, ACTION })) {
				cx.text(toast.action, look.action_text);
			};
		}
		if (look.closable) {
			headless::@button(cx, look.close_button, cx.on_click(handle, (headless::ToastMsg) { toast.id, DISMISS })) {
				cx.icon(look.close, look.close_icon);
			};
		}
	};
}

<*
 Lay out the toasts of `handle` as `stack` says, each drawn by `toast_card` in `look_of`, or in `toast_look` of the
 theme. Make it in the view that covers the window: `kit::toasts(cx, self.toaster);`.
*>
fn void toasts(Cx* cx, entity::Handle{Toaster} handle, ToastStack stack = TOAST_STACK, ToastLookOf look_of = null) {
	ToastLook look = look_of ? look_of(cx.theme()) : toast_look(cx.theme());
	headless::@toaster(cx, handle, stack ; Toast* t) {
		toast_card(cx, handle, t, look);
	};
}

<*
 Lay out the toasts of `handle` as `stack` says, the body drawing each: `toast_card` for the kit's look, in a look of
 the app's own or not, or anything for a toast whose `custom` the app set.
 `kit::@toasts(cx, self.toaster ; kit::Toast* t) { if (t.custom) draw_upload(cx, t); else kit::toast_card(...); };`
*>
macro void @toasts(Cx* cx, entity::Handle{Toaster} handle, ToastStack stack = TOAST_STACK; @body(Toast* toast)) {
	headless::@toaster(cx, handle, stack ; Toast* t) {
		@body(t);
	};
}
