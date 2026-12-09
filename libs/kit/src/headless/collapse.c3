// Collapsible content: shown while open, its height moving between closed and the content's.
module qbui::kit::headless;
import qbui, std::time;

<* How long collapsible content takes to open or close. *>
const Duration COLLAPSE_TIME = 200 * time::MS;

<*
 Content that is shown while `open` and not rendered while closed. With `content`, a Measure the app keeps for it, its
 height moves between 0 and the content's over COLLAPSE_TIME as it opens and closes, cut to the moving height; without
 one it opens and closes at once. Pair it with a header of the app's that toggles `open`, such as `@button`.
*>
macro void @collapse(Cx* cx, bool open, Measure* content = null; @body()) {
	if (!content) {
		if (open) @body();
		return;
	}
	float target = open ? content.h : 0;
	// before the content was measured there is no height to move to: once it is, a new motion starts there at once
	float h = cx.tween(target, COLLAPSE_TIME, key: content.h > 0 ? 1 : 0);
	bool moving = h != target;
	if (!open && !moving) return;
	Style outer = { .flex = COLUMN, .clip = true };
	// at rest the content sizes it, so it can grow while open; moving from closed, 0 is 0, not the content's height
	if (moving) outer.h = h ?: qbui::ZERO;
	cx.@div(outer) {
		cx.@div({ .flex = COLUMN, .measure = content }) {
			@body();
		};
	};
}
