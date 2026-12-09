// A chat transcript: messages in a scrolling column that follows the newest content as it arrives, rendering only the
// messages in view.
module qbui::kit::headless;
import qbui, qbui::entity, std::math, std::collections::list;

<* How close to the end, in logical pixels, a transcript scrolled by the user still counts as at the end. *>
const float TRANSCRIPT_END_SLACK = 2;

<*
 The state of a chat transcript: where it is scrolled, the heights of its messages as they were last measured, and
 whether it follows the end. Make one with `transcript`, create it as an entity and lay it out with `@transcript` in
 the app's render, which gives the body each message in view. While `following`, content added at the end keeps the
 view at the end; scrolling up stops it, and scrolling back to the end or `jump_to_end` starts it again.
*>
struct Transcript {
	Scroll scroll;
	RowHeights rows; // each message's height: measured once shown, `estimate` before
	List{Measure} measures; // where layout writes the height of each message it laid out
	float estimate; // the height of a message not yet shown, in logical pixels
	bool following;
	bool jumping; // `jump_to_end` was asked for, to be done in the next render
}

<* A transcript that follows its end; messages not yet shown count as `estimate` logical pixels high. *>
fn Transcript transcript(float estimate = 80) {
	Transcript t = { .estimate = estimate, .following = true };
	t.rows.init(mem);
	t.measures.init(mem);
	return t;
}

<* Free the heights it keeps. *>
fn void Transcript.free(&self) {
	self.rows.free();
	self.measures.free();
}

<* Scroll to the end and follow it again, as the button shown while it does not follow does. *>
fn void Transcript.jump_to_end(&self, Cx* cx) => self.jumping = true;

// Keep a height for each of `count` messages: the old ones keep theirs, new ones get the estimate.
fn void sync_rows(Transcript* self, sz count) @private {
	sz had = self.rows.len();
	if (had == count) return;
	@pool() {
		float[] kept = mem::temp_array(float, math::min(had, count));
		foreach (i, &h : kept) *h = self.rows.height(i);
		self.rows.reset(count, self.estimate);
		foreach (i, h : kept) self.rows.set(i, h);
	};
	self.measures.clear();
	for (sz i = 0; i < count; i++) self.measures.push({ .h = i < had ? self.rows.height(i) : 0 });
}

// Take the heights layout wrote for the messages it laid out.
fn void take_measures(Transcript* self) @private {
	foreach (i, m : self.measures) {
		if (m.h > 0 && m.h != self.rows.height(i)) self.rows.set(i, m.h);
	}
}

// Whether the user left the end: the last layout put the view above it, which only scrolling does while following.
fn void notice_scrolling(Transcript* self) @private {
	if (self.jumping) {
		self.following = true;
		self.jumping = false;
		return;
	}
	if (self.scroll.view_h <= 0) return; // not laid out yet
	self.following = self.scroll.y >= self.scroll.max_y - TRANSCRIPT_END_SLACK;
}

<*
 Lay out the transcript of `handle` with `count` messages in a scrolling region with `style` (its `gap` is not used:
 give messages their own spacing); the body renders message `row`, at its natural height. Only the messages in view
 are rendered, and space stands in for the rest. Call it in the render of the app, which renders again when the
 transcript changes.
*>
macro void @transcript(Cx* cx, entity::Handle{Transcript} handle, sz count, Style style = { }; @body(sz row)) {
	Transcript* t = handle.get(cx)!!;
	sync_rows(t, count);
	take_measures(t);
	notice_scrolling(t);

	style.scroll = &t.scroll;
	style.flex = COLUMN;
	style.gap = 0;
	float top = style.layout().padding.top;
	float view = t.scroll.view_h > 0 ? t.scroll.view_h : qbui::LIST_FIRST_VIEW;
	float y = t.scroll.y;
	if (t.following) {
		y = math::max(t.rows.top(count) + top - view, 0f); // where the end will be, for the messages to render
		t.scroll.y = float::max; // layout keeps it within the content: at the end
	}
	sz first = count ? t.rows.row_at(math::max(y - top, 0f)) : 0;
	sz last = first;
	while (last < count && t.rows.top(last) < y - top + view) last++;

	cx.@div(style) {
		if (first > 0) cx.box({ .h = t.rows.top(first) });
		for (sz row = first; row < last; row++) {
			cx.@div({ .flex = COLUMN, .key = (ulong)row + 1, .measure = &t.measures[row] }) {
				@body(row);
			};
		}
		if (last < count) cx.box({ .h = t.rows.top(count) - t.rows.top(last) });
	};
}
