// Controls without state of their own: the app keeps the value and passes it in, and each control sends the app's
// message when the user changes it. Buttons, checkboxes, radio groups, switches and tabs.
module qbui::kit;
import qbui, qbui::kit::headless, std::time;

<* How a button looks: what it does next to the others. *>
enum ButtonKind {
	DEFAULT,
	PRIMARY, // the main action of a form or dialog
	DANGER, // an action that destroys something
	GHOST, // no background until the pointer is over it, for toolbars
}

<* Room around the label of a button, a tab or a row, in steps of the theme's `space`. *>
const float CONTROL_PADDING @private = 3;

<* How long a control takes to move to its hover, pressed or checked look. *>
const Duration CONTROL_TRANSITION @private = qbui::ms(120);

<*
 A button that sends the message of `on` (a handler from `cx.on_click`) when clicked, or with Enter or Space while it
 has the focus, with `icon` before the label if it has one. A disabled one is faded and sends nothing.
*>
fn void button(Cx* cx, String label, On on, ButtonKind kind = DEFAULT, bool disabled = false, Icon icon = { }) {
	Theme* t = cx.theme();
	Style style = button_style(t, kind, disabled);
	style.gap = t.space * 1.5f;
	headless::@button(cx, style, on, disabled) {
		if (icon.id || icon.svg.len) cx.icon(icon, { .w = t.font_size.md });
		cx.text(label, { .nowrap = true });
	};
}

<*
 A square button showing only `icon`, as in a toolbar: a ghost button unless `kind` says otherwise. With `tip`, a
 tooltip names what it does, since the icon alone may not.
*>
fn void icon_button(Cx* cx, Icon icon, On on, ButtonKind kind = GHOST, bool disabled = false, String tip = "") {
	Theme* t = cx.theme();
	Style style = button_style(t, kind, disabled);
	style.px = style.py = t.space * 1.5f;
	if (!tip.len) {
		headless::@button(cx, style, on, disabled) {
			cx.icon(icon, { .w = t.font_size.md });
		};
		return;
	}
	@tooltip(cx, tip) {
		headless::@button(cx, style, on, disabled) {
			cx.icon(icon, { .w = t.font_size.md });
		};
	};
}

// The look of a button of `kind`; its children draw in the text color it sets.
fn Style button_style(Theme* t, ButtonKind kind, bool disabled) @private {
	Color bg;
	Color fg = t.text;
	Color border = t.border;
	switch (kind) {
		case DEFAULT: bg = t.surface;
		case PRIMARY:
			bg = t.primary;
			fg = t.on_primary;
			border = t.primary;
		case DANGER:
			bg = t.danger;
			fg = t.on_danger;
			border = t.danger;
		case GHOST: border = { };
	}
	Color hover = bg.a ? qbui::mix_color(bg, t.text, 0.08) : t.hover;
	Style style = {
		.flex = ROW,
		.px = t.space * CONTROL_PADDING,
		.py = t.space * 1.5f,
		.align = CENTER,
		.justify = CENTER,
		.rounded = t.radius.md,
		.bg = bg,
		.color = fg,
		.border = 1,
		.border_color = border,
		.hover = { .bg = hover },
		.pressed = { .bg = qbui::mix_color(hover, t.text, 0.08) },
		.focused = { .border_color = t.focus },
		.cursor = POINTER,
		.focusable = !disabled,
		.fade = disabled ? 0.5f : 0,
		.transition = { .duration = CONTROL_TRANSITION },
	};
	if (disabled) {
		style.hover = { };
		style.pressed = { };
		style.cursor = DEFAULT;
	}
	return style;
}

<*
 A checkbox with `label` beside it, sending the message of `on` when clicked or with Space; the app flips `checked`.
*>
fn void checkbox(Cx* cx, String label, bool checked, On on, bool disabled = false) {
	Theme* t = cx.theme();
	headless::@toggle(cx, choice_style(cx, disabled), checked, on, disabled ; bool on_) {
		cx.@div(
			{
				.w = 16,
				.h = 16,
				.align = CENTER,
				.justify = CENTER,
				.rounded = t.radius.sm,
				.border = 1,
				.border_color = checked ? t.primary : t.border,
				.bg = checked ? t.primary : t.surface,
				.transition = { .duration = CONTROL_TRANSITION },
			}
		) {
			if (checked) cx.icon(IconName.CHECK, { .w = 12, .color = t.on_primary });
		};
		cx.text(label, { .color = t.text, .nowrap = true });
	};
}

<*
 One radio button for each of `labels`, the one at `selected` chosen. Choosing one, by clicking it or with Up and Down
 while one has the focus, runs the method the arguments after `selected` name, as `cx.on_click` takes them, with its
 index added: `&T.choose` of the rendering entity, or `handle, &T.choose` of another, for
 `fn void T.choose(&self, Cx* cx, usz index)`.
*>
macro void @radio_group(Cx* cx, String[] labels, usz selected, ..., bool disabled = false) {
	Theme* t = cx.theme();
	cx.@div({ .flex = COLUMN, .gap = t.space }) {
		foreach (usz i, label : labels) {
			headless::@radio(
				cx,
				choice_style(cx, disabled),
				i,
				labels.len,
				selected,
				...$vaarg,
				disabled: disabled ; bool chosen
			) {
				radio_mark(cx, chosen, label);
			};
		}
	};
}

fn void radio_mark(Cx* cx, bool selected, String label) @private {
	Theme* t = cx.theme();
	cx.@div(
		{
			.w = 16,
			.h = 16,
			.align = CENTER,
			.justify = CENTER,
			.rounded = 8,
			.border = selected ? 5 : 1,
			.border_color = selected ? t.primary : t.border,
			.bg = t.surface,
			.transition = { .duration = CONTROL_TRANSITION },
		}
	) {
	};
	cx.text(label, { .color = t.text, .nowrap = true });
}

<* A switch with `label` beside it, on or off, sending the message of `on` when clicked or with Space. *>
fn void toggle_switch(Cx* cx, String label, bool is_on, On on, bool disabled = false) {
	Theme* t = cx.theme();
	headless::@toggle(cx, choice_style(cx, disabled), is_on, on, disabled ; bool on_) {
		cx.@div(
			{
				.w = 32,
				.h = 18,
				.p = 2,
				.justify = is_on ? END : START,
				.rounded = 9,
				.bg = is_on ? t.primary : t.border,
				.transition = { .duration = CONTROL_TRANSITION },
			}
		) {
			cx.box(
				{
					.w = 14,
					.h = 14,
					.rounded = 7,
					.bg = is_on ? t.on_primary : t.surface,
					.shadow = { .y = 1, .blur = 2, .color = { 0, 0, 0, 64 } },
					.transition = { .duration = CONTROL_TRANSITION, .layout = true }, // the knob slides
				}
			);
		};
		cx.text(label, { .color = t.text, .nowrap = true });
	};
}

<*
 A row of tabs, the one at `selected` underlined. Choosing one, by clicking it or with Left and Right while one has the
 focus, runs the method the arguments after `selected` name, as in `@radio_group`, with its index:
 `fn void T.show(&self, Cx* cx, usz index)`.
*>
macro void @tabs(Cx* cx, String[] labels, usz selected, ...) {
	Theme* t = cx.theme();
	cx.@div({ .flex = ROW }) {
		foreach (usz i, label : labels) {
			Style tab = {
				.flex = COLUMN,
				.border = 1,
				.border_color = { },
				.rounded = t.radius.sm,
				.hover = { .bg = t.hover },
				.focused = { .border_color = t.focus },
				.cursor = POINTER,
			};
			headless::@tab(cx, tab, i, labels.len, selected, ...$vaarg ; bool shown) {
				cx.text(
					label,
					{
						.px = t.space * CONTROL_PADDING,
						.py = t.space * 1.5f,
						.pt = t.space * 1.5f + 2, // as much again as the underline below, so the label sits mid-tab
						.color = shown ? t.text : t.muted,
						.nowrap = true,
					}
				);
				cx.box({ .h = 2, .bg = shown ? t.primary : { }, .transition = { .duration = CONTROL_TRANSITION } });
			};
		}
	};
}

fn Style choice_style(Cx* cx, bool disabled) @private {
	Theme* t = cx.theme();
	return {
		.flex = ROW,
		.align = CENTER,
		.gap = t.space * 2,
		.px = t.space,
		.py = t.space / 2,
		.rounded = t.radius.sm,
		.border = 1,
		.border_color = { },
		.focused = { .border_color = t.focus },
		.cursor = disabled ? DEFAULT : POINTER,
		.focusable = !disabled,
		.fade = disabled ? 0.5f : 0,
	};
}
