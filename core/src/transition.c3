// Style transitions: an element with `Style.transition` moves its colors, fade and laid-out rect toward new values
// over the transition instead of jumping. The App remembers what each such element showed by its key.
module cubeui;
import flex, std::math, std::time, std::collections::map, std::collections::list;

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

<* What a transitioning element showed and is moving to; kept by its key from frame to frame. *>
struct Moving {
	Shown from;
	Shown to;
	Duration start; // frame time the motion started
	uint pass; // the transition pass that last saw the element; older ones are dropped
}

<* The values a transition moves. The rect leaves out the scrolling of the regions around it. *>
struct Shown {
	flex::Rect rect;
	Color bg;
	Color border_color;
	Color color;
	float fade;
}

<*
 Move every element under `root` with a transition from what it showed toward its new values at the frame time:
 its colors (hover colors included) and fade, which drawing takes from `Element.look`, and its rect with its
 children. Call it after layout, before drawing, with `hovered` from the same layout. Elements met for the first
 time take their values at once.
*>
fn void App.run_transitions(&self, Element* root, Element* hovered) {
	if (!self.moving.allocator) self.moving.init(self.allocator);
	self.transition_pass++;
	self.transitions_running = false;
	transition_tree(self, root, hovered, 0, 0);
	@pool() {
		List{ulong} gone;
		gone.tinit();
		self.moving.@each(; ulong key, Moving m) {
			if (m.pass != self.transition_pass) gone.push(key);
		};
		foreach (key : gone) self.moving.remove(key);
	};
}

// Post-order, so a parent's motion carries children that move on their own. (sx, sy) is the scrolling of the
// regions around `e`, kept out of the compared rects so scrolling is not animated.
fn void transition_tree(App* self, Element* e, Element* hovered, float sx, float sy) @private {
	float child_sx = sx;
	float child_sy = sy;
	if (e.style.scroll) {
		child_sx += e.style.scroll.x;
		child_sy += e.style.scroll.y;
	}
	for (Element* c = e.first_child; c; c = c.next) transition_tree(self, c, hovered, child_sx, child_sy);
	if ((long)e.style.transition.duration <= 0) {
		e.looked = false; // a retained mount may have shown a transition before
		return;
	}

	Style* s = &e.style;
	Shown target = { // without layout the rect stays out of the motion: always the same, never moved
		.rect = s.transition.layout ? { e.rect.x + sx, e.rect.y + sy, e.rect.w, e.rect.h } : { },
		.bg = s.bg,
		.border_color = s.border_color,
		.color = s.color,
		.fade = s.fade,
	};
	if (hovered && e.contains(hovered)) {
		if (s.hover.bg.a) target.bg = s.hover.bg;
		if (s.hover.border_color.a) target.border_color = s.hover.border_color;
	}

	// the style stays as rendered, since a view that does not render again keeps its tree; drawing takes `look`
	Shown shown = move_toward(self, e.key(), target, s.transition);
	e.look = shown;
	e.looked = true;
	if (!s.transition.layout) return;
	move(e, shown.rect.x - target.rect.x, shown.rect.y - target.rect.y); // layout sets the rect again each frame
	e.rect.w = shown.rect.w;
	e.rect.h = shown.rect.h;
}

// What the element of `key` shows at the frame time on its way to `target`; a new target starts a new motion from
// what it shows now.
fn Shown move_toward(App* self, ulong key, Shown target, Transition transition) @private {
	Moving*? found = self.moving.get_ref(key);
	if (catch found) {
		self.moving.set(key, { .from = target, .to = target, .start = self.time, .pass = self.transition_pass });
		return target;
	}

	Moving* m = found;
	m.pass = self.transition_pass;
	Shown now = shown_at(m, transition, self.time);
	if (!same(m.to, target)) {
		m.from = now;
		m.to = target;
		m.start = self.time;
	}
	if ((long)self.time - (long)m.start < (long)transition.duration) self.transitions_running = true;
	return shown_at(m, transition, self.time);
}

fn Shown shown_at(Moving* m, Transition transition, Duration now) @private {
	float t = (float)((long)now - (long)m.start) / (float)(long)transition.duration;
	if (t >= 1) return m.to;
	float k = transition.ease.at(t);
	Shown a = m.from;
	Shown b = m.to;
	return {
		.rect = {
			mix(a.rect.x, b.rect.x, k),
			mix(a.rect.y, b.rect.y, k),
			mix(a.rect.w, b.rect.w, k),
			mix(a.rect.h, b.rect.h, k)
		},
		.bg = mix_color(a.bg, b.bg, k),
		.border_color = mix_color(a.border_color, b.border_color, k),
		.color = mix_color(a.color, b.color, k),
		.fade = mix(a.fade, b.fade, k),
	};
}

fn bool same(Shown a, Shown b) @private {
	return a.rect.x == b.rect.x && a.rect.y == b.rect.y && a.rect.w == b.rect.w && a.rect.h == b.rect.h && bitcast(
		a.bg,
		uint
	) == bitcast(
		b.bg,
		uint
	) && bitcast(
		a.border_color,
		uint
	) == bitcast(b.border_color, uint) && bitcast(a.color, uint) == bitcast(b.color, uint) && a.fade == b.fade;
}

fn float mix(float a, float b, float t) @private => a + (b - a) * t;

// `a` moved toward `b` by `t`. A color with alpha 0 is unset, so it takes the other's color, fading only its alpha.
fn Color mix_color(Color a, Color b, float t) @private {
	if (!a.a) a = { b.r, b.g, b.b, 0 };
	if (!b.a) b = { a.r, a.g, a.b, 0 };
	return {
		(char)math::clamp(math::round(mix(a.r, b.r, t)), 0f, 255f),
		(char)math::clamp(math::round(mix(a.g, b.g, t)), 0f, 255f),
		(char)math::clamp(math::round(mix(a.b, b.b, t)), 0f, 255f),
		(char)math::clamp(math::round(mix(a.a, b.a, t)), 0f, 255f),
	};
}
