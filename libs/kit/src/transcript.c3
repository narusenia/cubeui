// A chat transcript in the kit's look: the headless transcript with a button back to the end while it does not
// follow it.
module qbui::kit;
import qbui, qbui::entity, qbui::kit::headless;

<* The state of a chat transcript; see `kit::headless::Transcript`. *>
alias Transcript = headless::Transcript;

<* A transcript that follows its end; see `kit::headless::transcript`. *>
fn Transcript transcript(float estimate = 80) => headless::transcript(estimate);

<*
 Lay out the transcript of `handle` with `count` messages, as `headless::@transcript` does, with a "Latest" button over
 its foot while the user has scrolled away from the end, which goes back to it and follows it again. `style` is the
 scrolling region's; the body renders message `row`.
*>
macro void @transcript(Cx* cx, entity::Handle{Transcript} handle, sz count, Style style = { }; @body(sz row)) {
	Theme* t = cx.theme();
	if (!style.grow && !style.h) style.grow = 1;
	cx.@div({ .flex = COLUMN, .grow = style.grow, .h = style.h, .w = style.w }) {
		style.grow = 1;
		style.h = 0;
		style.w = 0;
		headless::@transcript(cx, handle, count, style ; sz row) {
			@body(row);
		};
		if (!handle.get(cx)!!.following) {
			float height = t.font_size.md * 2;
			// takes no room, and is lifted over the foot of the messages
			cx.@div({ .overlay = true, .flex = ROW, .justify = CENTER, .y = -height - t.space * 3 }) {
				kit::button(
					cx,
					"Latest",
					cx.on_click(handle, &Transcript.jump_to_end),
					icon: qbui::icon(Lucide.ARROW_DOWN)
				);
			};
		}
	};
}
