// Toasts: short notifications stacked in a corner of the window that go by themselves; what each shows is the app's.
module qbui::kit::headless;
import qbui, qbui::entity, std::math, std::time, std::collections::list;

<* How long a toast shows before it goes, unless the toast or the toaster says otherwise. *>
const Duration TOAST_DURATION = qbui::ms(4000);

<* A toast's or a toaster's duration that keeps toasts until they are dismissed. *>
const Duration TOAST_FOREVER = (Duration)long::max;

<* How long a toast takes to come in and to go. *>
const Duration TOAST_MOTION = qbui::ms(250);

<* What a toast tells: the kit draws an icon and colors per kind. A LOADING toast stays until it is updated. *>
enum ToastKind {
	DEFAULT,
	SUCCESS,
	INFO,
	WARNING,
	ERROR,
	LOADING,
}

<*
 A toast: what the app gives the toaster's `show` and `update`, and what the body of `@toaster` gets to draw. The
 toaster keeps its own copies of the strings and the action's message.
*>
struct Toast {
	ToastKind kind;
	String title;
	String description; // under the title; empty = none
	Icon icon; // zero = the look's for the kind
	String action; // the label of the action button; empty = none
	On on_action; // from `cx.handler`: sent when the action button is pressed, which also dismisses the toast
	Duration duration; // 0 = the toaster's; TOAST_FOREVER = until dismissed
	ulong custom; // the app's own: a body draws a toast with it as it likes; 0 = the default content
	// kept by the toaster
	ulong id;
	Kept action_chosen; // sent when its action is chosen: the message of `on_action`, kept
	bool dismissed; // going away
	anim::Tween{float} shown; // 0 to 1, as it comes in and goes
	Duration left; // of its duration, while its timer does not run
	Duration resumed; // when its timer started last
	TimerId timer; // 0 = none: paused, kept, or dismissed
	Measure size; // from the last layout
}

<*
 Toasts, oldest first, each on the heap. Make one with `toaster`, create it as an entity, lay it out with `@toaster`.
*>
struct Toaster {
	List{Toast*} toasts;
	Duration duration; // of a toast that sets none; TOAST_FOREVER = until dismissed
	bool hovered; // the pointer is over the stack: it is expanded and the timers wait
	ulong last_id;
	Allocator allocator;
}

<* What the toaster's elements and timers tell it. *>
struct ToastMsg {
	ulong id; // 0 = the stack
	ToastEvent event;
}

<* Something that happened to a toast or to the stack. *>
enum ToastEvent {
	EXPIRE, // its duration passed
	DISMISS, // the close button, Escape, or the app
	ACTION, // the action button
	GONE, // it finished going away
	ENTER, // the pointer came over the stack
	LEAVE,
}

<* Where the stack goes in the window. *>
enum ToastPosition {
	TOP_LEFT,
	TOP_CENTER,
	TOP_RIGHT,
	BOTTOM_LEFT,
	BOTTOM_CENTER,
	BOTTOM_RIGHT,
}

<* How `@toaster` lays out the stack; start from TOAST_STACK: `{ ...headless::TOAST_STACK, .position = TOP_CENTER }`. *>
struct ToastStack {
	ToastPosition position;
	float offset; // logical pixels from the window's edges
	float width; // of each toast
	float gap; // between toasts in a list
	float peek; // how far each toast behind the front one shows, while stacked
	int max_shown; // the newest this many show; older ones wait behind them
	bool expand; // always a list, not only while the pointer is over the stack
}

<* The kit's stack: at the bottom right, 356 wide, three toasts, stacked until the pointer comes over it. *>
const ToastStack TOAST_STACK = {
	.position = BOTTOM_RIGHT,
	.offset = 24,
	.width = 356,
	.gap = 12,
	.peek = 10,
	.max_shown = 3,
};

<* A toaster without toasts, whose toasts stay `duration` and live in `allocator`; free it with `free`. *>
fn Toaster toaster(Duration duration = TOAST_DURATION, Allocator allocator = mem) {
	Toaster t = { .duration = duration, .allocator = allocator };
	t.toasts.init(allocator);
	return t;
}

<* Free the toasts and their strings. *>
fn void Toaster.free(&self) {
	foreach (t : self.toasts) free_toast(self, t);
	self.toasts.free();
}

<* The toast `id`, or NOT_FOUND once it went. *>
fn Toast*? Toaster.find(&self, ulong id) {
	foreach (t : self.toasts) if (t.id == id) return t;
	return NOT_FOUND~;
}

<*
 Show `toast` in this toaster from a handler or a render, newest in front; returns its id, for `update` and `dismiss`.
 `duration` 0 takes the toaster's, TOAST_FOREVER keeps it until dismissed, and a LOADING toast stays until `update`
 gives it another kind. The toaster copies its strings and keeps the message of its action:
 `self.toaster.show(cx, { .title = "Saved", .description = path, .kind = SUCCESS });`
*>
fn ulong entity::Handle{Toaster}.show(handle, Cx* cx, Toast toast) {
	ulong id;
	handle.@change(cx ; Toaster* self) {
		Toast* t = alloc::new(self.allocator, Toast);
		id = ++self.last_id;
		*t = { .id = id };
		set_content(self, cx, t, toast);
		t.shown.to(cx.app, 1f, TOAST_MOTION);
		self.toasts.push(t);
		start_timer(self, cx, handle, t);
	};
	return id;
}

<*
 Give the toast `id` the content of `toast` (kind, texts, icon, action, duration and `custom`), keeping its place, and
 start its duration again: a LOADING toast becomes SUCCESS or ERROR when its work ends. One that went is ignored.
*>
fn void entity::Handle{Toaster}.update(handle, Cx* cx, ulong id, Toast toast) {
	handle.@change(cx ; Toaster* self) {
		Toast* t = self.find(id) ?? null;
		if (t && !t.dismissed) {
			stop_timer(t, cx);
			free_content(self, t);
			set_content(self, cx, t, toast);
			t.left = (Duration)0;
			start_timer(self, cx, handle, t);
		}
	};
}

<* Send the toast `id` away. One that went is ignored. *>
fn void entity::Handle{Toaster}.dismiss(handle, Cx* cx, ulong id) {
	handle.@change(cx ; Toaster* self) {
		dismiss(self, cx, handle, id);
	};
}

<* Send every toast away. *>
fn void entity::Handle{Toaster}.dismiss_all(handle, Cx* cx) {
	handle.@change(cx ; Toaster* self) {
		foreach (t : self.toasts) dismiss(self, cx, handle, t.id);
	};
}

<* Deprecated: use `handle.show(cx, toast)`. *>
fn ulong add_toast(
	Cx* cx,
	entity::Handle{Toaster} handle,
	Toast toast
) @deprecated("use handle.show(cx, toast)") => handle.show(cx, toast);

<* Deprecated: use `handle.update(cx, id, toast)`. *>
fn void update_toast(
	Cx* cx,
	entity::Handle{Toaster} handle,
	ulong id,
	Toast toast
) @deprecated("use handle.update(cx, id, toast)") => handle.update(cx, id, toast);

<* Deprecated: use `handle.dismiss(cx, id)`. *>
fn void dismiss_toast(
	Cx* cx,
	entity::Handle{Toaster} handle,
	ulong id
) @deprecated("use handle.dismiss(cx, id)") => handle.dismiss(cx, id);

<* Deprecated: use `handle.dismiss_all(cx)`. *>
fn void dismiss_toasts(
	Cx* cx,
	entity::Handle{Toaster} handle
) @deprecated("use handle.dismiss_all(cx)") => handle.dismiss_all(cx);

<* Answer the toaster's timers and the elements `@toaster` makes. *>
fn void Toaster.update(&self, Cx* cx, ToastMsg msg) {
	entity::Handle{Toaster} handle = entity::current(cx);
	switch (msg.event) {
		case EXPIRE:
			if (try t = self.find(msg.id)) t.timer = (TimerId)0;
			dismiss(self, cx, handle, msg.id);
		case DISMISS:
			dismiss(self, cx, handle, msg.id);
		case ACTION:
			if (try t = self.find(msg.id)) cx.send(t.action_chosen);
			dismiss(self, cx, handle, msg.id);
		case GONE:
			foreach (i, t : self.toasts) {
				if (t.id != msg.id) continue;
				free_toast(self, t);
				self.toasts.remove_at(i);
				break;
			}
		case ENTER:
			if (self.hovered) return cx.skip_render();
			self.hovered = true;
			foreach (t : self.toasts) stop_timer(t, cx);
		case LEAVE:
			if (!self.hovered) return cx.skip_render();
			self.hovered = false;
			foreach (t : self.toasts) start_timer(self, cx, handle, t);
	}
}

<*
 Lay out the toasts of `handle` in a popup at a corner or the middle of an edge of the window, as `stack` says, and call
 the body for each with the toast, whose element (`stack.width` wide) it fills: `toast.title`, `toast.kind` and
 `toast.custom` tell it what to draw. Stacked, the newest is in front and the older ones peek out behind it, narrower;
 while the pointer is over the stack it opens into a list, and the toasts' durations wait. A toast comes in and goes
 with a slide and a fade; Escape on a focused toast dismisses it. Make it in the view that covers the window.
 `headless::@toaster(cx, self.toaster ; headless::Toast* t) { cx.text(t.title); };`
*>
macro void @toaster(Cx* cx, entity::Handle{Toaster} handle, ToastStack stack = TOAST_STACK; @body(Toast* toast)) {
	Toaster* self = handle.get(cx)!!;
	if (!self.toasts.len()) return;
	bool expanded = stack.expand || self.hovered;
	bool top = stack.position.ordinal <= ToastPosition.TOP_RIGHT.ordinal;
	sz count = self.toasts.len();
	sz first = math::max((sz)0, count - stack.max_shown); // the oldest that shows
	Toast* front = self.toasts[^1];
	cx.@popup(
		{ .side = INSIDE, .in_window = true, .gap = stack.offset, .align = toast_align(stack.position) },
		{ .flex = COLUMN, .align = CENTER, .w = stack.width, .gap = expanded ? stack.gap : 0 },
		cx.on_enter(handle, (ToastMsg) { 0, ENTER }),
		cx.on_leave(handle, (ToastMsg) { 0, LEAVE })
	) {
		for (sz i = 0; i < count - first; i++) {
			// newest last, drawn in front; a list at the top has the newest at the top
			sz index = expanded && top ? count - 1 - i : first + i;
			Toast* t = self.toasts[index];
			Style style = toast_style(cx, t, front, stack, count - 1 - index, expanded, top);
			cx.@div(style, cx.on_key("escape", handle, (ToastMsg) { t.id, DISMISS })) {
				@body(t);
			};
		}
	};
}

// The element of toast `t`, `depth` behind the front one.
fn Style toast_style(Cx* cx, Toast* t, Toast* front, ToastStack stack, sz depth, bool expanded, bool top) @private {
	float shown = cx.animate(&t.shown);
	float toward_edge = top ? -1f : 1f;
	Style style = {
		.key = t.id,
		.w = stack.width,
		.measure = &t.size,
		.fade = 1 - shown,
		.y = (1 - shown) * 16 * toward_edge,
		.focusable = true,
		.transition = { ...transition::SMOOTH, .layout = true },
	};
	if (expanded || !depth) return style;
	style.overlay = true;
	style.w = stack.width * (1 - 0.05f * depth);
	style.y -= stack.peek * depth * toward_edge;
	if (front.size.h > 0) style.h = front.size.h; // as tall as the front one, so only its edge shows
	style.clip = true;
	return style;
}

// Where the popup of the stack goes in the window.
fn float[<2>] toast_align(ToastPosition position) @private {
	switch (position) {
		case TOP_LEFT: return { 0, 0 };
		case TOP_CENTER: return { 0.5f, 0 };
		case TOP_RIGHT: return { 1, 0 };
		case BOTTOM_LEFT: return { 0, 1 };
		case BOTTOM_CENTER: return { 0.5f, 1 };
		case BOTTOM_RIGHT: return { 1, 1 };
	}
}

fn void dismiss(Toaster* self, Cx* cx, entity::Handle{Toaster} handle, ulong id) @private {
	Toast*? t = self.find(id);
	if (catch t) return;
	if (t.dismissed) return;
	stop_timer(t, cx);
	t.dismissed = true;
	t.shown.to(cx.app, 0f, TOAST_MOTION, ease::IN_CUBIC);
	handle.send_after(cx, TOAST_MOTION, (ToastMsg) { id, GONE });
}

// Start the timer of `t` with what is left of its duration, unless it waits: the pointer is over the stack, it is
// LOADING, kept until dismissed, or going.
fn void start_timer(Toaster* self, Cx* cx, entity::Handle{Toaster} handle, Toast* t) @private {
	if ((ulong)t.timer || t.dismissed || t.kind == LOADING) return;
	Duration duration = t.duration ?: self.duration;
	if (duration == TOAST_FOREVER) return;
	if (!(long)t.left) t.left = duration;
	if (self.hovered) return;
	t.resumed = cx.now();
	t.timer = handle.send_after(cx, t.left, (ToastMsg) { t.id, EXPIRE });
}

// Stop the timer of `t`, keeping what is left of its duration.
fn void stop_timer(Toast* t, Cx* cx) @private {
	if (!(ulong)t.timer) return;
	cx.cancel_timer(t.timer);
	t.timer = (TimerId)0;
	Duration left = t.left - (cx.now() - t.resumed);
	t.left = (long)left > 0 ? left : (Duration)1; // 0 would start the whole duration again
}

fn void set_content(Toaster* self, Cx* cx, Toast* t, Toast content) @private {
	t.kind = content.kind;
	t.title = content.title.copy(self.allocator);
	t.description = content.description.copy(self.allocator);
	t.icon = content.icon;
	t.action = content.action.copy(self.allocator);
	t.duration = content.duration;
	t.custom = content.custom;
	t.on_action = { };
	cx.keep(&t.action_chosen, content.on_action);
}

fn void free_content(Toaster* self, Toast* t) @private {
	alloc::free(self.allocator, t.title.ptr);
	alloc::free(self.allocator, t.description.ptr);
	alloc::free(self.allocator, t.action.ptr);
	t.action_chosen.free();
}

fn void free_toast(Toaster* self, Toast* t) @private {
	free_content(self, t);
	alloc::free(self.allocator, t);
}
