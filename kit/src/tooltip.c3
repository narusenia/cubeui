// Tooltips: a short text in a popup under an element, after the pointer rests on it or the focus is in it a moment.
module qbui::kit;
import qbui, qbui::entity, std::time;

<* How long the pointer rests on an element before its tooltip shows. *>
const Duration TOOLTIP_DELAY = qbui::ms(500);

<* Which tooltip shows, kept as a global of the App the first tooltip creates. *>
struct Tips {
	ulong pending; // the tooltip whose element the pointer is on, waiting for TOOLTIP_DELAY; 0 = none
	ulong shown; // 0 = none
	TimerId timer;
}

<* What the elements of tooltips tell `Tips`. *>
struct TipMsg {
	ulong key; // which tooltip
	TipEvent event;
}

<* Something that happened to the element of a tooltip. *>
enum TipEvent {
	ENTER,
	LEAVE,
	DUE, // TOOLTIP_DELAY passed after ENTER
}

<* Follow the pointer and the focus over the elements of tooltips, and show one once it rested long enough. *>
fn void Tips.update(&self, Cx* cx, TipMsg msg) {
	switch (msg.event) {
		case ENTER:
			if ((ulong)self.timer) cx.cancel_timer(self.timer);
			self.pending = msg.key;
			self.shown = 0;
			self.timer = entity::current{Tips}(cx).send_after(cx, TOOLTIP_DELAY, (TipMsg) { msg.key, DUE });
		case LEAVE:
			if (self.pending != msg.key) return cx.skip_render();
			if ((ulong)self.timer) cx.cancel_timer(self.timer);
			self.timer = (TimerId)0;
			self.pending = 0;
			self.shown = 0;
		case DUE:
			self.timer = (TimerId)0;
			if (self.pending != msg.key) return cx.skip_render();
			self.shown = msg.key;
	}
}

<*
 An element with the style and the body, whose `text` shows in a popup under it (or on its `side`) after the pointer
 rests on it, or the focus is inside it, for TOOLTIP_DELAY, until the pointer leaves it or the focus moves away:
 `kit::@tooltip(cx, "Save the file") { kit::button(...); };`.
*>
macro void @tooltip(Cx* cx, String text, Style style = { }, PopupSide side = BELOW; @body()) {
	entity::Handle{Tips} tips = tips_handle(cx);
	ulong key = tip_key(cx, text, $$LINE);
	bool shown = cx.global(Tips)!!.shown == key; // read, so that the view renders again when it shows
	cx.@div(
		style,
		cx.on_enter(tips, (TipMsg) { key, ENTER }),
		cx.on_leave(tips, (TipMsg) { key, LEAVE }),
		cx.on_focus(tips, (TipMsg) { key, ENTER }),
		cx.on_blur(tips, (TipMsg) { key, LEAVE })
	) {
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

// The App's Tips, made on first use.
fn entity::Handle{Tips} tips_handle(Cx* cx) @private {
	if (try h = qbui::global_handle(cx, Tips)) return h;
	return qbui::set_global(cx, (Tips) { });
}

// Tooltips are told apart by their text, the line that makes them and where in the tree they go, as rows made in a
// loop are; 0 is kept for none.
fn ulong tip_key(Cx* cx, String text, ulong line) @private {
	ulong h = 1469598103934665603ul ^ line;
	if (cx.parent) {
		h = (h ^ cx.parent.key()) * 1099511628211ul;
		for (Element* c = cx.parent.first_child; c; c = c.next) h = (h ^ 1) * 1099511628211ul; // the index it gets
	}
	foreach (c : text) h = (h ^ c) * 1099511628211ul;
	return h ?: 1;
}
