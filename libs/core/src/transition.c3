// Style transitions: an element with `Style.transition` moves its colors, fade and laid-out rect toward new values
// over the transition instead of jumping. The App remembers what each such element showed by its key.
module qbui;
import flex, qbui::logging, std::math, std::time, std::collections::map, std::collections::list;

<*
 How an element moves to new colors and fade: over `duration` along `ease`; with `layout`, its position and size
 follow layout changes the same way. A duration of 0 = no transition.
*>
struct Transition {
	Duration duration;
	Ease ease;
	// off by default: an element moved by something else that animates (a panel opening above it) would lag behind
	bool layout;
}

<* The colors and fade an element shows; a transition moves them, and drawing takes them from `Element.look`. *>
struct Look {
	Color bg;
	Color border_color;
	Color color;
	float fade;
	Gradient gradient;
}

<* What a transitioning element showed and is moving to, kept by its key: its rect and its look, each on its own. *>
struct Moving {
	flex::Rect rect_from; // relative to the nearest ancestor with a layout transition, scrolling left out
	flex::Rect rect_to;
	Duration rect_start; // frame time the rect started moving
	Look look_from;
	Look look_to;
	Duration look_start;
	uint layout_pass; // the passes that last saw the element; an element not seen in the last one is dropped
	uint look_pass;
	bool has_rect; // the rect or the look was seen before, so a change moves it
	bool has_look;
}

<*
 Move every element under `root` with a transition from what it showed toward its new values at the frame time:
 first rects (with their children), then, with `hovered` set to what is under the pointer where the elements now
 are, colors (hover and pressed colors included) and fade, which drawing takes from `Element.look`. Call it after
 layout, before drawing. Elements met for the first time take their values at once.
*>
fn void App.run_transitions(&self, Element* root) {
	if (!self.window.moving.allocator) self.window.moving.init(self.allocator);
	self.window.transition_pass++;
	self.window.transitions_running = false;
	layout_tree(self, root, 0, 0, 0, 0);
	self.window.hovered = hit_test(root, self.window.pointer_x, self.window.pointer_y);
	look_tree(
		self,
		root,
		self.window.hovered,
		self.pressed_element(),
		self.drop_element(root),
		self.focused_element(root)
	);
	fade_scroll_bars(self, root, self.window.hovered);
	@pool() {
		List{ulong} gone;
		gone.tinit();
		self.window.moving.@each(; ulong key, Moving m) {
			if (m.look_pass != self.window.transition_pass) gone.push(key);
		};
		foreach (key : gone) self.window.moving.remove(key);
	};
}

// The entry of `key` for a rect motion (`layout`) or a look motion; null when another element with the same key
// already used it for that motion in this pass.
fn Moving* entry(App* self, ulong key, bool layout) @private {
	if (catch self.window.moving.get_ref(key)) self.window.moving.set(key, { });
	Moving* m = self.window.moving.get_ref(key)!!;
	uint* seen = layout ? &m.layout_pass : &m.look_pass;
	if (*seen == self.window.transition_pass) {
		if (!self.warned_same_key) logging::warn("elements with a transition share key %d; only the first moves", key);
		self.warned_same_key = true;
		return null;
	}
	*seen = self.window.transition_pass;
	return m;
}

// Post-order, so a parent's motion carries children that move on their own. (sx, sy) is the scrolling of the
// regions around `e`, kept out of the compared rects so scrolling is not animated; (ox, oy) is where the nearest
// ancestor with a layout transition is laid out, so a child's rect leaves out that ancestor's motion.
fn void layout_tree(App* self, Element* e, float sx, float sy, float ox, float oy) @private {
	Transition t = e.style.transition;
	bool moves = (long)t.duration > 0 && t.layout;
	float child_ox = moves ? e.rect.x + sx : ox;
	float child_oy = moves ? e.rect.y + sy : oy;
	float child_sx = sx;
	float child_sy = sy;
	if (e.style.scroll) {
		child_sx += e.style.scroll.x;
		child_sy += e.style.scroll.y;
	}
	for (Element* c = e.first_child; c; c = c.next) layout_tree(self, c, child_sx, child_sy, child_ox, child_oy);
	if (!moves) return;

	flex::Rect target = { e.rect.x + sx - ox, e.rect.y + sy - oy, e.rect.w, e.rect.h };
	Moving* m = entry(self, e.key(), true);
	if (!m) return;
	if (!m.has_rect) {
		m.rect_from = target; // first seen: shown where it is
		m.rect_to = target;
		m.has_rect = true;
	} else if (!near(m.rect_to, target)) {
		m.rect_from = rect_at(m, t, self.time);
		m.rect_to = target;
		m.rect_start = self.time;
	}
	flex::Rect shown = rect_at(m, t, self.time);
	if (near(shown, m.rect_to)) {
		m.rect_from = m.rect_to; // done: a later longer duration does not replay it
	} else {
		self.window.transitions_running = true;
	}
	move(e, shown.x - target.x, shown.y - target.y); // layout sets the rect again each frame
	e.rect.w = shown.w;
	e.rect.h = shown.h;
}

fn void look_tree(App* self, Element* e, Element* hovered, Element* pressed, Element* drop, Element* focused) @private {
	for (Element* c = e.first_child; c; c = c.next) look_tree(self, c, hovered, pressed, drop, focused);
	Transition t = e.style.transition;
	e.looked = false; // a retained mount may have shown a transition before
	if ((long)t.duration <= 0) return;

	Style* s = &e.style;
	Hover colors = e.state_colors(hovered, pressed, drop, focused);
	Look target = { colors.bg, colors.border_color, s.color, s.fade, s.bg_gradient };
	Moving* m = entry(self, e.key(), false);
	if (!m) return;
	if (!m.has_look || self.theme_moving) {
		// first seen, or the theme already moves the colors, and following it again would lag behind it
		m.has_look = true;
		m.look_from = target;
		m.look_to = target;
	} else if (!same_look(m.look_to, target)) {
		m.look_from = look_at(m, t, self.time);
		m.look_to = target;
		m.look_start = self.time;
	}
	// the style stays as rendered, since a view that does not render again keeps its tree; drawing takes `look`
	e.look = look_at(m, t, self.time);
	e.looked = true;
	if (same_look(e.look, m.look_to)) {
		m.look_from = m.look_to;
	} else {
		self.window.transitions_running = true;
	}
}

// Show the auto-hiding thumbs of the scroll regions under `e` while they scroll or `hovered` is in them, and fade them
// out SCROLL_BAR_REST later, asking for frames until they are gone.
fn void fade_scroll_bars(App* self, Element* e, Element* hovered) @private {
	for (Element* c = e.first_child; c; c = c.next) fade_scroll_bars(self, c, hovered);
	Scroll* s = e.style.scroll;
	if (!s || e.style.scroll_bar.mode != AUTO_HIDE) return;

	bool over = false;
	for (Element* h = hovered; h && !over; h = h.parent) over = h == e;
	if (over || s.x != s.seen_x || s.y != s.seen_y) s.hide_at = self.time + SCROLL_BAR_REST + SCROLL_BAR_FADE;
	s.seen_x = s.x;
	s.seen_y = s.y;
	if (!s.hide_at || over) {
		s.shown = over ? 1 : 0; // a still pointer over it asks for no frames; leaving it moves the pointer
		return;
	}
	long left = (long)s.hide_at - (long)self.time;
	s.shown = math::clamp((float)left / (float)(long)SCROLL_BAR_FADE, 0f, 1f);
	// shortcut: frames run through the whole rest, not only the fade; wake with a timer if idle power matters
	if (s.shown > 0) self.window.transitions_running = true;
}

// The eased progress of a motion that started at `start`.
fn float progress(Transition t, Duration start, Duration now) @private {
	return t.ease.at((float)(now - start) / (float)t.duration);
}

fn flex::Rect rect_at(Moving* m, Transition t, Duration now) @private {
	if (now - m.rect_start >= t.duration) return m.rect_to;
	float k = progress(t, m.rect_start, now);
	flex::Rect a = m.rect_from;
	flex::Rect b = m.rect_to;
	return { mix(a.x, b.x, k), mix(a.y, b.y, k), mix(a.w, b.w, k), mix(a.h, b.h, k) };
}

fn Look look_at(Moving* m, Transition t, Duration now) @private {
	if (now - m.look_start >= t.duration) return m.look_to;
	float k = progress(t, m.look_start, now);
	Look a = m.look_from;
	Look b = m.look_to;
	return {
		mix_color(a.bg, b.bg, k),
		mix_color(a.border_color, b.border_color, k),
		mix_color(a.color, b.color, k),
		mix(a.fade, b.fade, k),
		mix_gradient(a.gradient, b.gradient, k),
	};
}

const float NEAR @private = 0.001f; // rects this close are the same: scrolling adds and takes away rounding

fn bool near(flex::Rect a, flex::Rect b) @private {
	return math::abs(
		a.x - b.x
	) < NEAR && math::abs(a.y - b.y) < NEAR && math::abs(a.w - b.w) < NEAR && math::abs(a.h - b.h) < NEAR;
}

fn bool same_look(Look a, Look b) @private {
	return same_color(
		a.bg,
		b.bg
	) && same_color(
		a.border_color,
		b.border_color
	) && same_color(a.color, b.color) && math::abs(a.fade - b.fade) < NEAR && same_gradient(a.gradient, b.gradient);
}

// Gradients of one kind and number of stops move their angle, colors and places; others change at once.
fn Gradient mix_gradient(Gradient a, Gradient b, float k) @private {
	if (a.kind != b.kind || a.count != b.count) return b;
	Gradient g = b;
	g.angle = mix(a.angle, b.angle, k);
	for (int i = 0; i < g.count; i++) {
		g.stops[i] = { mix_color(a.stops[i].color, b.stops[i].color, k), mix(a.stops[i].at, b.stops[i].at, k) };
	}
	return g;
}

fn bool same_gradient(Gradient a, Gradient b) @private {
	if (a.kind != b.kind || a.count != b.count || math::abs(a.angle - b.angle) >= NEAR) return false;
	for (int i = 0; i < a.count; i++) {
		if (!same_color(
			a.stops[i].color,
			b.stops[i].color
		) || math::abs(a.stops[i].at - b.stops[i].at) >= NEAR) return false;
	}
	return true;
}

fn bool same_color(Color a, Color b) @private => bitcast(a, uint) == bitcast(b, uint);

fn float mix(float a, float b, float t) @private => a + (b - a) * t;

<*
 `a` moved toward `b` by `t` (0 to 1). A color with alpha 0 is unset, so it takes the other's color, fading only its
 alpha.
*>
fn Color mix_color(Color a, Color b, float t) {
	if (!a.a) a = { b.r, b.g, b.b, 0 };
	if (!b.a) b = { a.r, a.g, a.b, 0 };
	return {
		(char)math::clamp(math::round(mix(a.r, b.r, t)), 0f, 255f),
		(char)math::clamp(math::round(mix(a.g, b.g, t)), 0f, 255f),
		(char)math::clamp(math::round(mix(a.b, b.b, t)), 0f, 255f),
		(char)math::clamp(math::round(mix(a.a, b.a, t)), 0f, 255f),
	};
}

module qbui::transition;
import qbui;

<* For small changes such as hover colors: 150 ms, ending slow. *>
const Transition QUICK = { .duration = qbui::ms(150), .ease = ease::OUT_QUAD };
<* For larger changes: 250 ms, ending slow. Add `.layout = true` with a splat to move the rect too. *>
const Transition SMOOTH = { .duration = qbui::ms(250), .ease = ease::OUT_CUBIC };
