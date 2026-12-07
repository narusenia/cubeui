// Behavior without a look: macros that put a control's focus, keys, pointer handling and messages on an element whose
// style and children the app gives. The kit's own controls are built on them.
module qbui::kit::headless;
import qbui;

<*
 A button: an element with `style` and the body inside, sending the message of `on` (a handler from `cx.on_click`)
 when clicked, or with Enter or Space while it has the focus. A disabled one takes no focus and sends nothing; its look
 is the style's.
*>
macro void @button(Cx* cx, Style style, On on, bool disabled = false; @body()) {
	style.focusable = !disabled;
	if (disabled) {
		cx.@div(style) {
			@body();
		};
	} else {
		cx.@div(style, on, cx.key_sends("enter", on), cx.key_sends("space", on)) {
			@body();
		};
	}
}

<*
 A checkbox or a switch: an element with `style`, sending the message of `on` when clicked or with Space; the app flips
 `checked`, which the body gets to draw: `headless::@toggle(cx, ROW, self.wrap, cx.on_click(&Form.flip); bool on)`.
*>
macro void @toggle(Cx* cx, Style style, bool checked, On on, bool disabled = false; @body(bool checked)) {
	style.focusable = !disabled;
	if (disabled) {
		cx.@div(style) {
			@body(checked);
		};
	} else {
		cx.@div(style, on, cx.key_sends("space", on)) {
			@body(checked);
		};
	}
}

<*
 The radio button at `index` of `count`, the one at `selected` chosen: an element with `style`, whose body gets whether
 it is the chosen one. Choosing it, by a click or Space, or another with Up and Down while it has the focus (wrapping
 around), runs the method the arguments after `selected` name, as `cx.on_click` takes them, with the index added. The
 app lays the buttons of a group out in an element of its own.
*>
macro void @radio(
	Cx* cx,
	Style style,
	usz index,
	usz count,
	usz selected,
	...,
	bool disabled = false; @body(bool chosen)
) {
	style.focusable = !disabled;
	if (disabled) {
		cx.@div(style) {
			@body(index == selected);
		};
	} else {
		// from the selected one, as the focus stays where it was
		usz before = selected ? selected - 1 : count - 1;
		usz after = selected + 1 < count ? selected + 1 : 0;
		On choose = cx.on_click(...$vaarg, index);
		cx.@div(
			style,
			choose,
			cx.key_sends("space", choose),
			cx.on_key("up", ...$vaarg, before),
			cx.on_key("down", ...$vaarg, after)
		) {
			@body(index == selected);
		};
	}
}

<*
 The tab at `index` of `count`, the one at `selected` shown: an element with `style`, whose body gets whether it is the
 shown one. A click, or Left and Right while a tab has the focus (wrapping around), runs the method the arguments after
 `selected` name, as in `@radio`, with the tab's index.
*>
macro void @tab(Cx* cx, Style style, usz index, usz count, usz selected, ...; @body(bool shown)) {
	style.focusable = true;
	usz before = selected ? selected - 1 : count - 1;
	usz after = selected + 1 < count ? selected + 1 : 0;
	cx.@div(
		style,
		cx.on_click(...$vaarg, index),
		cx.on_key("left", ...$vaarg, before),
		cx.on_key("right", ...$vaarg, after)
	) {
		@body(index == selected);
	};
}
