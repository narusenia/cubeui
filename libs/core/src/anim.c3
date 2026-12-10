// Animations held in entities: an entity keeps a Tween, Spring or Timeline as a field, starts it in `update`, and
// reads it in `render` with `cx.animate`, which renders the entity again on the next frame while it moves.
module qbui;
import std::math, std::time, std::collections::map, std::collections::list;

<*
 `n` milliseconds as a Duration: `qbui::ms(250)`. A constant `n` gives a constant, so it also works in `const`
 declarations, which `time::ms` does not.
*>
macro Duration ms(long #n) @safemacro => #n * time::MS;

<*
 The value of `anim`, a `Tween` or a `Spring`, at the frame time. While it moves, the entity renders again on the
 next frame, so frames are drawn only while something animates.
*>
macro Cx.animate(&self, anim) {
	if (anim.running(self.app.time)) self.notify();
	return anim.at(self.app.time);
}

<*
 `target`, reached over `duration` along `ease` whenever it changes, with no field to declare: the App keeps the
 motion for this call site of this entity, and `key`; calls that share a call site (in a loop, a helper called twice)
 are told apart by their order, so give them a `key` when the order can change. The first call shows `target` at once.
 Target is `float`, `float[<2>]` or `Color`. The entity renders again while it moves.
 @require self.elements != null : "call it in render"
*>
macro Cx.tween(&self, target, Duration duration, Ease ease = ease::OUT_CUBIC, ulong key = 0) {
	var $Value = $Typeof(target);
	float[<4>] goal = anim::to_vector{$Value}(target);
	bool first;
	Animated* a = animated(self, $$FILE, $$LINE, key, false, &first);
	if (first) {
		a.tween.set(goal);
	} else if (!same_vector(goal, a.tween.target)) {
		a.tween.to(self.app, goal, duration, ease);
	}
	if (a.tween.running(self.app.time)) self.notify();
	return anim::from_vector{$Value}(a.tween.at(self.app.time));
}

<*
 `target`, followed like a weight on a spring whenever it changes, with no field to declare, as `tween` does.
 Stiffness and damping of 0 take SPRING_STIFFNESS and SPRING_DAMPING.
 @require self.elements != null : "call it in render"
*>
macro Cx.spring(&self, target, float stiffness = 0, float damping = 0, ulong key = 0) {
	var $Value = $Typeof(target);
	float[<4>] goal = anim::to_vector{$Value}(target);
	bool first;
	Animated* a = animated(self, $$FILE, $$LINE, key, true, &first);
	a.spring.stiffness = stiffness;
	a.spring.damping = damping;
	if (first) {
		a.spring.set(goal);
	} else if (!same_vector(goal, a.spring.target)) {
		a.spring.to(self.app, goal);
	}
	if (a.spring.running(self.app.time)) self.notify();
	return anim::from_vector{$Value}(a.spring.at(self.app.time));
}

<* The motion of one `cx.tween` or `cx.spring` call site, kept by the App. *>
struct Animated @private {
	anim::Tween{float[<4>]} tween;
	anim::Spring{float[<4>]} spring;
	uint index; // the entity that reads it
	uint generation;
	uint renders; // the entity's render count when it last read it; a render that does not read it drops it
}

// The motion of this call site, made when `first`. A call site already read in this render (a loop without a key,
// a helper called twice, two calls in one macro, which all see the caller's line) takes the next free one, in call
// order.
fn Animated* animated(Cx* cx, String file, int line, ulong key, bool spring, bool* first) @private {
	App* app = cx.app;
	if (!app.animated.allocator) app.animated.init(app.allocator);
	uint view = cx.drawing(); // a region's motions are its own, as it renders alone
	entity::Slot* slot = &app.entities.slots[view];
	*first = false;
	for (ulong occurrence = 0;; occurrence++) {
		ulong id = 14695981039346656037; // FNV-1a
		ulong[*] parts = { view, slot.generation, (ulong)(uptr)file.ptr, (ulong)line, key, (ulong)spring, occurrence };
		foreach (part : parts) id = (id ^ part) * 1099511628211;
		if (catch app.animated.get_ref(id)) {
			app.animated.set(id, { .index = view, .generation = slot.generation });
			*first = true;
		}
		Animated* a = app.animated.get_ref(id)!!;
		if (!*first && a.renders == slot.renders) continue;
		a.renders = slot.renders;
		return a;
	}
}

// Drop the motions whose entity is gone, or rendered without reading them.
fn void drop_unread_motions(App* self) @private {
	if (!self.animated.allocator) return;
	@pool() {
		List{ulong} gone;
		gone.tinit();
		self.animated.@each(; ulong id, Animated a) {
			entity::Slot* slot = &self.entities.slots[a.index];
			if (!slot.live || slot.generation != a.generation || slot.renders != a.renders) gone.push(id);
		};
		foreach (id : gone) self.animated.remove(id);
	};
}

fn bool same_vector(float[<4>] a, float[<4>] b) @private => a.x == b.x && a.y == b.y && a.z == b.z && a.w == b.w;

<* The eased progress (0 to 1) of part `part` of `timeline` at the frame time; renders again while it plays. *>
macro float Cx.timeline(&self, Timeline* timeline, uint part) {
	if (timeline.running(self.app.time)) self.notify();
	return timeline.at(part, self.app.time);
}

<* The most parts a Timeline holds. *>
const uint TIMELINE_PARTS = 16;

<* `Timeline.repeat` for a timeline that plays until it is stopped. *>
const int FOREVER = -1;

<* One part of a Timeline: when it starts in a pass, how long it runs, and its easing. *>
struct TimelinePart @private {
	Duration start;
	Duration duration;
	Ease ease;
}

<*
 Parts placed one after another (`then`), together (`with`) or after a pause (`wait`), played as one; the whole
 repeats `repeat` more times (FOREVER: until `stop`), every other pass backward when `alternate` is set.
*>
struct Timeline {
	// shortcut: a fixed number of parts so a Timeline needs no allocator, raise TIMELINE_PARTS if one needs more
	TimelinePart[TIMELINE_PARTS] parts;
	uint len;
	Duration length; // of one pass: where its last part ends
	Duration pause; // added before the next part placed
	int repeat; // passes after the first; FOREVER = -1
	bool alternate;
	bool playing;
	Duration started; // frame time of `play`
}

<*
 Add a part that starts when every part before it has ended (after a `wait`, that much later); returns its number.
 @require self.len < TIMELINE_PARTS : "the timeline is full"
*>
fn uint Timeline.then(&self, Duration duration, Ease ease = { }) => add_part(self, self.length, duration, ease);

<*
 Add a part that starts with the part added last (after a `wait`, that much later); returns its number.
 @require self.len < TIMELINE_PARTS : "the timeline is full"
*>
fn uint Timeline.with(&self, Duration duration, Ease ease = { }) {
	return add_part(self, self.len ? self.parts[self.len - 1].start : (Duration)0, duration, ease);
}

<* Start the next part added `pause` later. *>
fn void Timeline.wait(&self, Duration pause) => self.pause += pause;

fn uint add_part(Timeline* self, Duration start, Duration duration, Ease ease) @private {
	start += self.pause;
	self.pause = (Duration)0;
	self.parts[self.len] = { start, duration, ease };
	if (start + duration > self.length) self.length = start + duration;
	return self.len++;
}

<* Play from the start at the frame time of `ctx` (the App or a Cx); a Cx renders its entity again. *>
macro void Timeline.play(&self, ctx) {
	self.started = qbui::app_of(ctx).time;
	self.playing = true;
	$if $defined(ctx.notify):
		ctx.notify();
	$endif
}

<* Stop where it is; every part reads 0 until `play`. *>
fn void Timeline.stop(&self) => self.playing = false;

<* Whether it is playing at `now` and has passes left. *>
fn bool Timeline.running(&self, Duration now) {
	if (!self.playing) return false;
	if (self.repeat == FOREVER) return true;
	return (long)now - (long)self.started < (long)self.length * ((long)self.repeat + 1);
}

<* The eased progress (0 to 1) of part `part` at `now`; 0 before `play`, and where the last pass left it after. *>
fn float Timeline.at(&self, uint part, Duration now) {
	if (!self.playing) return 0;
	long length = (long)self.length;
	if (length <= 0) return 1;
	long elapsed = math::max((long)now - (long)self.started, 0L);
	long pass = elapsed / length;
	long local = elapsed % length;
	if (self.repeat != FOREVER && pass > self.repeat) {
		pass = self.repeat;
		local = length;
	}
	if (self.alternate && pass % 2 == 1) local = length - local;

	TimelinePart p = self.parts[part];
	if ((long)p.duration <= 0) return local >= (long)p.start ? 1 : 0;
	return p.ease.at((float)(local - (long)p.start) / (float)(long)p.duration);
}

module qbui::anim <Value>;
import qbui, std::math, std::time;

<*
 A value moving from where it was to `target` over a duration, along an easing curve. Start it with `to`, read it
 in render with `cx.animate(&tween)`. Value is `float`, `float[<2>]`, `float[<4>]` or `Color`.
*>
struct Tween {
	Value from;
	Value target;
	Duration start; // frame time the motion started
	Duration duration; // 0 = at rest at `target`
	Ease ease;
}

<* Jump to `value` and rest there. *>
fn void Tween.set(&self, Value value) {
	self.from = value;
	self.target = value;
	self.duration = (Duration)0;
}

<*
 Move from the value shown at the frame time of `ctx` (the App or a Cx) to `target` over `duration`; a Cx renders
 its entity again.
*>
macro void Tween.to(&self, ctx, Value target, Duration duration, Ease ease = ease::OUT_CUBIC) {
	Duration now = qbui::app_of(ctx).time;
	self.from = self.at(now);
	self.target = target;
	self.start = now;
	self.duration = duration;
	self.ease = ease;
	$if $defined(ctx.notify):
		ctx.notify();
	$endif
}

<* The value at `now`. *>
fn Value Tween.at(&self, Duration now) {
	if (!self.running(now)) return self.target;
	float t = (float)(now - self.start) / (float)self.duration;
	return mix(self.from, self.target, self.ease.at(t));
}

<* Whether it still moves at `now`. *>
fn bool Tween.running(&self, Duration now) => (long)self.duration > 0 && now < self.start + self.duration;

<* Default stiffness of a Spring: how hard it pulls toward its target. *>
const float SPRING_STIFFNESS = 170;

<* Default damping of a Spring: how much it resists moving, against overshoot. *>
const float SPRING_DAMPING = 26;

<*
 A value pulled toward `target` like a weight on a spring, keeping its speed when the target changes. Start it with
 `to`, read it in render with `cx.animate(&spring)`. Stiffness and damping of 0 take SPRING_STIFFNESS and
 SPRING_DAMPING; the mass is 1.
*>
struct Spring {
	Value target;
	float stiffness;
	float damping;
	float[<4>] position; // the value as a vector, at `time`
	float[<4>] velocity; // per second
	Duration time; // whole SPRING_STEPs from the start, so the same times give the same values
	bool moving;
}

<* Jump to `value` and rest there. *>
fn void Spring.set(&self, Value value) {
	self.target = value;
	self.position = to_vector(value);
	self.velocity = { };
	self.moving = false;
}

<* Pull toward `target` from the frame time of `ctx` (the App or a Cx); a Cx renders its entity again. *>
macro void Spring.to(&self, ctx, Value target) {
	Duration now = qbui::app_of(ctx).time;
	advance(self, now);
	if (!self.moving) self.time = now;
	self.target = target;
	self.moving = true;
	$if $defined(ctx.notify):
		ctx.notify();
	$endif
}

<* The value at `now`. *>
fn Value Spring.at(&self, Duration now) {
	advance(self, now);
	return from_vector(self.position);
}

<* Whether it still moves at `now`. *>
fn bool Spring.running(&self, Duration now) {
	advance(self, now);
	return self.moving;
}

const Duration SPRING_STEP @private = time::MS;
const float SPRING_REST @private = 0.001f; // distance and speed under which it stops

// Move position and velocity to `now` in fixed steps, and stop once it rests on the target.
fn void advance(Spring* self, Duration now) @private {
	float stiffness = self.stiffness > 0 ? self.stiffness : SPRING_STIFFNESS;
	float damping = self.damping > 0 ? self.damping : SPRING_DAMPING;
	float dt = (float)SPRING_STEP.to_sec();
	float[<4>] goal = to_vector(self.target);
	while (self.moving && self.time + SPRING_STEP <= now) {
		float[<4>] force = (goal - self.position) * stiffness - self.velocity * damping;
		self.velocity += force * dt;
		self.position += self.velocity * dt;
		self.time += SPRING_STEP;
		float[<4>] off = goal - self.position;
		if (math::abs(off).max() < SPRING_REST && math::abs(self.velocity).max() < SPRING_REST) {
			self.position = goal;
			self.velocity = { };
			self.moving = false;
		}
	}
}

// `a` moved toward `b` by `t` (0 to 1, or past it for overshooting curves).
fn Value mix(Value a, Value b, float t) @private {
	float[<4>] from = to_vector(a);
	return from_vector(from + (to_vector(b) - from) * t);
}

<* `v` as the vector animations move. *>
fn float[<4>] to_vector(Value v) {
	$switch Value:
		$case float[<4>]:
			return v;
		$case float:
			return { v, 0, 0, 0 };
		$case float[<2>]:
			return { v.x, v.y, 0, 0 };
		$case Color:
			return { v.r, v.g, v.b, v.a };
	$endswitch
}

<* The value of vector `v`, as `to_vector` made it. *>
fn Value from_vector(float[<4>] v) {
	$switch Value:
		$case float[<4>]:
			return v;
		$case float:
			return v.x;
		$case float[<2>]:
			return v.xy;
		$case Color:
			float[<4>] c = math::clamp(
				math::round(v),
				(float[<4>]) { 0, 0, 0, 0 },
				(float[<4>]) { 255, 255, 255, 255 }
			);
			return { (char)c.x, (char)c.y, (char)c.z, (char)c.w };
	$endswitch
}
