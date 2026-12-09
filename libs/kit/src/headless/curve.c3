// Keyframes of curves over time, their values between the keys, and the edits a curve editor makes to them.
module qbui::kit::headless;
import qbui, std::math, std::collections::list;

<* How a curve goes from a key to the next. *>
enum Interp {
	BEZIER, // along a cubic Bézier through the keys' handles
	LINEAR, // along a straight line
	CONSTANT, // at the key's value until the next key
}

<*
 A key of a curve: a value at a time, with the handles that shape a Bézier segment on either side, as offsets from
 the key in time and value.
*>
struct Keyframe {
	double time, value;
	double in_time, in_value; // the handle toward the key before: in_time <= 0
	double out_time, out_value; // the handle toward the key after: out_time >= 0
	Interp interp; // the segment from this key to the next
	bool broken; // the handles move apart; otherwise moving one turns the other to stay on a line with it
	bool selected;
}

<* A key at `time` and `value` with flat handles `ease` long in time on both sides: 0 = none. *>
fn Keyframe keyframe(double time, double value, double ease = 0, Interp interp = BEZIER) {
	return { .time = time, .value = value, .in_time = -ease, .out_time = ease, .interp = interp };
}

<* One channel of keys, such as a layer's x, drawn in its own color. *>
struct Curve {
	String name;
	Color color;
	List{Keyframe} keys; // by time
}

<* A curve of `keys`, which it copies; they must be in order of time. *>
fn Curve curve(String name, Color color, Keyframe[] keys, Allocator allocator = mem) {
	Curve c = { .name = name, .color = color };
	c.keys.init(allocator);
	foreach (k : keys) c.keys.push(k);
	return c;
}

<* Free the keys. *>
fn void Curve.free(&self) => self.keys.free();

<* The curve's value at `time`: the first key's before it, the last key's after it, and the segments' between. *>
fn double Curve.value_at(&self, double time) {
	sz n = self.keys.len();
	if (!n) return 0;
	if (time <= self.keys[0].time) return self.keys[0].value;
	if (time >= self.keys[^1].time) return self.keys[^1].value;
	sz i = 0;
	while (self.keys[i + 1].time < time) i++;
	return segment_value(&self.keys[i], &self.keys[i + 1], time);
}

<*
 The four control points of the Bézier segment from `a` to `b`, in time and value. The handles' times are kept
 between the keys, so that the segment has one value at each time.
*>
fn double[2][4] bezier_points(Keyframe* a, Keyframe* b) {
	double span = b.time - a.time;
	return {
		{ a.time, a.value },
		{ a.time + math::clamp(a.out_time, 0.0, span), a.value + a.out_value },
		{ b.time + math::clamp(b.in_time, -span, 0.0), b.value + b.in_value },
		{ b.time, b.value },
	};
}

fn double cubic(double p0, double p1, double p2, double p3, double s) @private {
	double r = 1 - s;
	return r * r * r * p0 + 3 * r * r * s * p1 + 3 * r * s * s * p2 + s * s * s * p3;
}

fn double segment_value(Keyframe* a, Keyframe* b, double time) @private {
	double span = b.time - a.time;
	if (span <= 0) return b.value;
	switch (a.interp) {
		case CONSTANT:
			return a.value;
		case LINEAR:
			return a.value + (b.value - a.value) * (time - a.time) / span;
		case BEZIER:
			double[2][4] p = bezier_points(a, b);
			// the time grows along the segment, so halving finds the point at `time`
			double lo = 0;
			double hi = 1;
			for (int i = 0; i < 60; i++) {
				double s = (lo + hi) / 2;
				if (cubic(p[0][0], p[1][0], p[2][0], p[3][0], s) < time) {
					lo = s;
				} else {
					hi = s;
				}
			}
			return cubic(p[0][1], p[1][1], p[2][1], p[3][1], (lo + hi) / 2);
	}
}

<* `value` at the nearest multiple of `step`; unchanged when `step` is 0. *>
fn double snap(double value, double step) => step > 0 ? math::round(value / step) * step : value;

<* What a drag in a curve editor moves. *>
enum CurveDrag {
	NONE,
	KEYS, // the selected keys
	HANDLE_IN, // a key's handle toward the key before
	HANDLE_OUT,
	BOX, // a box that selects the keys in it
}

<*
 The curves of a curve editor and the edits made to them: selecting keys, moving them with snapping, editing
 handles, and adding and deleting keys. A drag starts with `press_key` or `press_handle`, goes on with
 `move_keys` or `move_handle` and ends with `release`.
*>
struct CurveEdit {
	List{Curve} curves;
	double frame; // times snap to its multiples, such as 1.0 / 30 for 30 frames a second; 0 = none
	double value_step; // values snap to its multiples; 0 = none
	CurveDrag drag;
	sz curve, key; // the key the drag holds, or whose handle it holds
	double moved_time, moved_value; // how far the drag has moved the keys
}

<* Free the curves. *>
fn void CurveEdit.free(&self) {
	foreach (&c : self.curves) c.free();
	self.curves.free();
}

<* Add a curve of `keys`, in order of time; returns its index. *>
fn sz CurveEdit.add(&self, String name, Color color, Keyframe ...keys) {
	if (!self.curves.allocator) self.curves.init(mem);
	self.curves.push(curve(name, color, keys));
	return self.curves.len() - 1;
}

<* Unselect every key. *>
fn void CurveEdit.select_none(&self) {
	foreach (&c : self.curves) {
		foreach (&k : c.keys) k.selected = false;
	}
}

<* How many keys are selected. *>
fn sz CurveEdit.selected(&self) {
	sz n = 0;
	foreach (&c : self.curves) {
		foreach (&k : c.keys) if (k.selected) n++;
	}
	return n;
}

<* Select the keys between times `t0` and `t1` and values `v0` and `v1`, in any order; `add` keeps the others. *>
fn void CurveEdit.select_box(&self, double t0, double v0, double t1, double v1, bool add = false) {
	if (!add) self.select_none();
	double[2] times = { math::min(t0, t1), math::max(t0, t1) };
	double[2] values = { math::min(v0, v1), math::max(v0, v1) };
	foreach (&c : self.curves) {
		foreach (&k : c.keys) {
			if (k.time >= times[0] && k.time <= times[1] && k.value >= values[0] && k.value <= values[1]) {
				k.selected = true;
			}
		}
	}
}

<*
 Start moving the selected keys from key `key` of curve `curve`, as a press on it does. An unselected key becomes the
 selection, or joins it with `add`; with `add` a selected key leaves it, and nothing moves.
*>
fn void CurveEdit.press_key(&self, sz curve, sz key, bool add = false) {
	Keyframe* k = &self.curves[curve].keys[key];
	if (add && k.selected) {
		k.selected = false;
		self.drag = NONE;
		return;
	}
	if (!k.selected && !add) self.select_none();
	k.selected = true;
	self.drag = KEYS;
	self.curve = curve;
	self.key = key;
	self.moved_time = 0;
	self.moved_value = 0;
}

<*
 Move the selected keys `time` and `value` from where the drag started. The held key snaps to the frames and the
 value steps, and the others move as far as it does. Returns whether anything moved.
*>
fn bool CurveEdit.move_keys(&self, double time, double value) {
	if (self.drag != KEYS) return false;
	Keyframe* held = &self.curves[self.curve].keys[self.key];
	double from_time = held.time - self.moved_time;
	double from_value = held.value - self.moved_value;
	double dt = snap(from_time + time, self.frame) - from_time;
	double dv = snap(from_value + value, self.value_step) - from_value;
	if (dt == self.moved_time && dv == self.moved_value) return false;
	foreach (i, &c : self.curves) {
		foreach (&k : c.keys) {
			if (!k.selected) continue;
			k.time += dt - self.moved_time;
			k.value += dv - self.moved_value;
		}
		sz follow = sort_keys(c, i == self.curve ? self.key : 0);
		if (i == self.curve) self.key = follow;
	}
	self.moved_time = dt;
	self.moved_value = dv;
	return true;
}

// Put the keys of `c` back in order of time after a move, and return where the key at `follow` went.
fn sz sort_keys(Curve* c, sz follow) @private {
	for (sz i = 1; i < c.keys.len(); i++) {
		for (sz j = i; j > 0 && c.keys[j - 1].time > c.keys[j].time; j--) {
			c.keys.swap(j - 1, j);
			if (follow == j) {
				follow = j - 1;
			} else if (follow == j - 1) {
				follow = j;
			}
		}
	}
	return follow;
}

<* Start moving a handle of key `key` of curve `curve`: the one after it when `out`. `split` breaks the handles. *>
fn void CurveEdit.press_handle(&self, sz curve, sz key, bool out, bool split = false) {
	Keyframe* k = &self.curves[curve].keys[key];
	if (split) k.broken = true;
	self.drag = out ? HANDLE_OUT : HANDLE_IN;
	self.curve = curve;
	self.key = key;
}

<*
 Put the held handle at `time` and `value`, its time kept on its side of the key. Unless the handles are broken, the
 other turns to point the opposite way and keeps its length. Returns whether anything moved.
*>
fn bool CurveEdit.move_handle(&self, double time, double value) {
	if (self.drag != HANDLE_IN && self.drag != HANDLE_OUT) return false;
	Keyframe* k = &self.curves[self.curve].keys[self.key];
	double dt = time - k.time;
	double dv = value - k.value;
	if (self.drag == HANDLE_OUT) {
		k.out_time = math::max(dt, 0.0);
		k.out_value = dv;
		if (!k.broken) align(k.out_time, k.out_value, &k.in_time, &k.in_value);
	} else {
		k.in_time = math::min(dt, 0.0);
		k.in_value = dv;
		if (!k.broken) align(k.in_time, k.in_value, &k.out_time, &k.out_value);
	}
	return true;
}

// Turn the handle at `other_time`, `other_value` to point away from the one at `time`, `value`, keeping its length.
fn void align(double time, double value, double* other_time, double* other_value) @private {
	double length = math::sqrt(time * time + value * value);
	if (length == 0) return;
	double other = math::sqrt(*other_time * *other_time + *other_value * *other_value);
	*other_time = -time / length * other;
	*other_value = -value / length * other;
}

<* End the drag. *>
fn void CurveEdit.release(&self) => self.drag = NONE;

<*
 Add a key to curve `curve` at `time`, snapped to the frames, on the curve's value there, with flat handles a third
 of the way to its neighbors. Returns its index, or nothing when a key is already at that time.
*>
fn sz? CurveEdit.add_key(&self, sz curve, double time) {
	Curve* c = &self.curves[curve];
	time = snap(time, self.frame);
	sz at = 0;
	while (at < c.keys.len() && c.keys[at].time < time) at++;
	if (at < c.keys.len() && c.keys[at].time == time) return NOT_FOUND~;
	Keyframe k = keyframe(time, c.value_at(time));
	if (at > 0) k.in_time = (c.keys[at - 1].time - time) / 3;
	if (at < c.keys.len()) k.out_time = (c.keys[at].time - time) / 3;
	if (at > 0) k.interp = c.keys[at - 1].interp;
	c.keys.insert_at(at, k);
	return at;
}

<* Delete the selected keys; returns whether there were any. *>
fn bool CurveEdit.delete_selected(&self) {
	self.drag = NONE; // a drag may hold a key that goes
	bool deleted;
	foreach (&c : self.curves) {
		for (sz i = c.keys.len(); i > 0; i--) {
			if (!c.keys[i - 1].selected) continue;
			c.keys.remove_at(i - 1);
			deleted = true;
		}
	}
	return deleted;
}
