// Tooltips in the kit's look: a short text in a raised box under an element.
module qbui::kit;
import qbui, qbui::kit::headless, std::time;

<* How long the pointer rests on an element before its tooltip shows. *>
const Duration TOOLTIP_DELAY = headless::TOOLTIP_DELAY;

<* Which tooltip shows; see `kit::headless::Tips`. *>
alias Tips = headless::Tips;

<*
 An element with the style and the body, whose `text` shows in a popup under it (or on its `side`) after the pointer
 rests on it, or the focus is inside it, for TOOLTIP_DELAY, until the pointer leaves it or the focus moves away:
 `kit::@tooltip(cx, "Save the file") { kit::button(...); };`.
*>
macro void @tooltip(Cx* cx, String text, Style style = { }, PopupSide side = BELOW; @body()) {
	headless::@tooltip_area(cx, text, style ; bool shown) {
		@body();
		if (shown) tip_popup(cx, text, side);
	};
}

fn void tip_popup(Cx* cx, String text, PopupSide side) @private {
	Theme* t = cx.theme();
	cx.@popup(
		{ .side = side, .gap = 6 },
		{
			.px = t.space * 2,
			.py = t.space,
			.bg = t.popover,
			.border = 1,
			.border_color = t.border,
			.rounded = t.radius.sm,
			.shadow = t.shadow,
		}
	) {
		cx.text(text, { .font_size = t.font_size.sm, .color = t.text, .max_w = 320 });
	};
}
