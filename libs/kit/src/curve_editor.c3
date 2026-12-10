// Keyframes of curves over time in a pan and zoom view, with keys and handles to drag.
module qbui::kit;
import qbui, std::math;

alias Interp = headless::Interp;
alias Keyframe = headless::Keyframe;
alias Curve = headless::Curve;
alias CurveEdit = headless::CurveEdit;

<*
 A curve editor: an entity that draws the curves of `edit` in the pan and zoom view `view`, time along x and value
 along y. A press selects a key, Shift adds to the selection, and a drag moves the selected keys, snapping to
 `edit.frame` and `edit.value_step`. A drag from an empty place selects the keys in a box. The selected keys show their
 handles; a drag on one turns both, and with Alt breaks them. A double click adds a key to the nearest curve, and
 Delete or Backspace deletes the selected ones. Make one with `curve_editor`; learn of changes with `on_change` and
 `on_commit`.
*>
struct CurveEditor {
	CurveEdit edit;
	Handle{PanZoom} view;
	Style style; // the editor's, such as its size
	bool has_playhead; // draw a line at `playhead`
	double playhead; // the time being shown, as a player sets it
	float press_x, press_y; // the pointer at the press of the drag, in view pixels
	float box_x, box_y; // the pointer during a box selection
	bool edited; // the drag has changed a key
	Kept changed; // see `on_change`
	Kept committed; // see `on_commit`
}

<*
 An editor shown through `view`, a pan and zoom view the editor makes an entity of and releases with itself, whose
 times snap to multiples of `frame` and values to multiples of `value_step` (0 = no snapping). Add curves with
 `edit.add`. `ctx` is the App or a Cx.
*>
macro CurveEditor curve_editor(
	ctx,
	PanZoom view = pan_zoom(flip_y: true),
	double frame = 0,
	double value_step = 0,
	Style style = { .grow = 1 }
) {
	return { .edit = { .frame = frame, .value_step = value_step }, .view = qbui::create(ctx, view), .style = style };
}

<*
 Send the message, or run the method, given as `cx.on_click` takes them, whenever a key or handle changes, on every step
 of a drag.
*>
macro void Handle{CurveEditor}.on_change(self, Cx* cx, ...) => cx.keep(&self.peek(cx).changed, cx.handler(...$vaarg));

<*
 Send the message, or run the method, given as `cx.on_click` takes them, once a change is done: at the end of a drag
 that changed something, and after a key is
 added or deleted. A good moment to keep a step of the undo history.
*>
macro void Handle{CurveEditor}.on_commit(self, Cx* cx, ...) => cx.keep(&self.peek(cx).committed, cx.handler(...$vaarg));

<* Free the curves. *>
fn void CurveEditor.free(&self) {
	self.edit.free();
	self.changed.free();
	self.committed.free();
}

const float KEY_SIZE = 8; // a key's square, in logical pixels
const float HIT = 7; // how near the pointer must be to a key or handle

// What is under the pointer.
enum CurveHitKind @private {
	NOTHING,
	KEY,
	HANDLE_IN,
	HANDLE_OUT,
}

struct CurveHit @private {
	CurveHitKind kind;
	sz curve, key;
}

// The view pixels of `time` and `value` in `v`.
fn float[<2>] at_view(PanZoom* v, double time, double value) @private {
	return { (float)v.x.to_view(time), (float)v.y.to_view(value) };
}

fn bool near(float[<2>] p, float x, float y) @private => math::abs(p.x - x) <= HIT && math::abs(p.y - y) <= HIT;

// Whether key `i` of `c` shows its handle before (`out` false) or after it: a selected key next to a Bézier segment.
fn bool shows_handle(Curve* c, sz i, bool out) @private {
	if (!c.keys[i].selected) return false;
	if (out) return i + 1 < c.keys.len() && c.keys[i].interp == BEZIER;
	return i > 0 && c.keys[i - 1].interp == BEZIER;
}

// The key or handle at `x`, `y`; handles first, as they lie over the curve near their keys.
fn CurveHit hit(CurveEdit* edit, PanZoom* v, float x, float y) @private {
	foreach (ci, &c : edit.curves) {
		foreach (i, &k : c.keys) {
			if (shows_handle(c, i, true) && near(at_view(v, k.time + k.out_time, k.value + k.out_value), x, y)) {
				return { HANDLE_OUT, ci, i };
			}
			if (shows_handle(c, i, false) && near(at_view(v, k.time + k.in_time, k.value + k.in_value), x, y)) {
				return { HANDLE_IN, ci, i };
			}
		}
	}
	foreach (ci, &c : edit.curves) {
		foreach (i, &k : c.keys) {
			if (near(at_view(v, k.time, k.value), x, y)) return { KEY, ci, i };
		}
	}
	return { };
}

// The curve nearest to `y` at `x`, within a few pixels.
fn sz? nearest_curve(CurveEdit* edit, PanZoom* v, float x, float y) @private {
	double time = v.x.to_content(x);
	sz? best = NOT_FOUND~;
	double least = HIT * 2;
	foreach (ci, &c : edit.curves) {
		double d = math::abs(v.y.to_view(c.value_at(time)) - y);
		if (d > least) continue;
		least = d;
		best = ci;
	}
	return best;
}

fn void editor_changed(CurveEditor* self, Cx* cx) @private {
	self.edited = true;
	cx.send(self.changed);
}

fn void editor_commit(CurveEditor* self, Cx* cx) @private {
	cx.send(self.changed);
	cx.send(self.committed);
}

fn void editor_press(CurveEditor* self, Cx* cx, PanZoom* v, PointerEvent e) @private {
	if (e.clicks == 2) {
		if (try curve = nearest_curve(&self.edit, v, e.x, e.y)) {
			if (try key = self.edit.add_key(curve, v.x.to_content(e.x))) {
				self.edit.select_none();
				self.edit.curves[curve].keys[key].selected = true;
				editor_commit(self, cx);
			}
		}
		return;
	}
	CurveHit h = hit(&self.edit, v, e.x, e.y);
	switch (h.kind) {
		case KEY:
			self.edit.press_key(h.curve, h.key, add: e.mods.shift);
		case HANDLE_IN:
		case HANDLE_OUT:
			self.edit.press_handle(h.curve, h.key, out: h.kind == HANDLE_OUT, split: e.mods.alt);
		case NOTHING:
			if (!e.mods.shift) self.edit.select_none();
			self.edit.drag = BOX;
			self.box_x = e.x;
			self.box_y = e.y;
	}
}

<* Select, move and add keys and turn handles with the left button; pass the others on to the view, to pan. *>
fn void CurveEditor.use_pointer(&self, Cx* cx, PointerEvent e) {
	PanZoom* v = self.view.get(cx);
	switch (e.kind) {
		case POINTER_DOWN:
			if (e.button != qbui::LEFT_BUTTON) return cx.propagate();
			cx.focus_self();
			self.press_x = e.x;
			self.press_y = e.y;
			self.edited = false;
			editor_press(self, cx, v, e);
		case POINTER_MOVE:
			switch (self.edit.drag) {
				case KEYS:
					double time = v.x.to_content(e.x) - v.x.to_content(self.press_x);
					double value = v.y.to_content(e.y) - v.y.to_content(self.press_y);
					if (!self.edit.move_keys(time, value)) return cx.skip_render();
					editor_changed(self, cx);
				case HANDLE_IN:
				case HANDLE_OUT:
					self.edit.move_handle(v.x.to_content(e.x), v.y.to_content(e.y));
					editor_changed(self, cx);
				case BOX:
					self.box_x = e.x;
					self.box_y = e.y;
				case NONE:
					return cx.propagate();
			}
		case POINTER_UP:
			if (self.edit.drag == NONE) return cx.propagate();
			if (self.edit.drag == BOX) {
				self.edit.select_box(
					v.x.to_content(self.press_x),
					v.y.to_content(self.press_y),
					v.x.to_content(e.x),
					v.y.to_content(e.y),
					add: true
				);
			}
			if (self.edited) cx.send(self.committed);
			self.edit.release();
		default:
	}
}

<* Delete the selected keys with Delete or Backspace. *>
fn void CurveEditor.use_key(&self, Cx* cx, KeyEvent e) {
	if (e.key != Key.DELETE && e.key != Key.BACKSPACE) return cx.propagate();
	if (!self.edit.delete_selected()) return cx.skip_render();
	editor_commit(self, cx);
}

<* The view's axes and the box being dragged, for drawing. *>
struct CurveView {
	ViewAxis x, y;
	float[4] box; // the box selection's corners, or all 0
	bool has_playhead;
	float playhead; // in view pixels
}

<* Draw the editor in its pan and zoom view, with rulers. *>
fn void CurveEditor.render(&self, Cx* cx) {
	cx.adopt(self.view);
	Style outer = self.style;
	outer.flex = COLUMN;
	// the view's region takes the focus, and the keys it does not use come up to here
	cx.@div(outer, cx.on_key_down(&CurveEditor.use_key)) {
		@pan_zoom(cx, self.view, { .grow = 1 } ; PanZoom* v) {
			CurveView seen = { v.x, v.y, { }, self.has_playhead, (float)v.x.to_view(self.playhead) };
			if (self.edit.drag == BOX) seen.box = { self.press_x, self.press_y, self.box_x, self.box_y };
			Style area = { .grow = 1, .flex = COLUMN };
			cx.@div(area, cx.on_pointer(&CurveEditor.use_pointer)) {
				cx.canvas({ .grow = 1 }, &CurveEditor.draw, seen);
			};
		};
	};
}

fn void draw_grid(Canvas* c, CurveView* v) @private {
	Color line = c.theme.border.alpha(110);
	headless::@ticks(&v.x, c.width, 60 ; double value, double at) {
		c.rect((float)at, 0, 1, c.height, line);
	};
	headless::@ticks(&v.y, c.height, 60 ; double value, double at) {
		c.rect(0, (float)at, c.width, 1, line);
	};
}

fn float vx(CurveView* v, double time) @private => (float)v.x.to_view(time);

fn float vy(CurveView* v, double value) @private => (float)v.y.to_view(value);

fn void draw_curve(Canvas* c, CurveView* v, Curve* curve) @private {
	if (!curve.keys.len()) return;
	c.begin_path();
	c.move_to(0, vy(v, curve.keys[0].value));
	c.line_to(vx(v, curve.keys[0].time), vy(v, curve.keys[0].value));
	for (sz i = 0; i + 1 < curve.keys.len(); i++) {
		Keyframe* a = &curve.keys[i];
		Keyframe* b = &curve.keys[i + 1];
		switch (a.interp) {
			case CONSTANT:
				c.line_to(vx(v, b.time), vy(v, a.value));
				c.line_to(vx(v, b.time), vy(v, b.value));
			case LINEAR:
				c.line_to(vx(v, b.time), vy(v, b.value));
			case BEZIER:
				double[2][4] p = headless::bezier_points(a, b);
				c.curve_to(
					vx(v, p[1][0]),
					vy(v, p[1][1]),
					vx(v, p[2][0]),
					vy(v, p[2][1]),
					vx(v, p[3][0]),
					vy(v, p[3][1])
				);
		}
	}
	c.line_to(c.width, vy(v, curve.keys[^1].value));
	c.stroke(curve.color, 2);
}

fn void draw_handle(Canvas* c, CurveView* v, Keyframe* k, double time, double value, Color color) @private {
	float kx = (float)v.x.to_view(k.time);
	float ky = (float)v.y.to_view(k.value);
	float hx = (float)v.x.to_view(k.time + time);
	float hy = (float)v.y.to_view(k.value + value);
	c.begin_path();
	c.move_to(kx, ky);
	c.line_to(hx, hy);
	c.stroke(color, 1);
	c.begin_path();
	c.circle(hx, hy, 3.5f);
	c.fill(color);
}

fn void draw_keys(Canvas* c, CurveView* v, Curve* curve) @private {
	Theme* t = c.theme;
	foreach (i, &k : curve.keys) {
		if (shows_handle(curve, i, false)) draw_handle(c, v, k, k.in_time, k.in_value, t.text);
		if (shows_handle(curve, i, true)) draw_handle(c, v, k, k.out_time, k.out_value, t.text);
		float kx = (float)v.x.to_view(k.time);
		float ky = (float)v.y.to_view(k.value);
		float half = KEY_SIZE / 2;
		c.rect(kx - half - 1, ky - half - 1, KEY_SIZE + 2, KEY_SIZE + 2, k.selected ? t.text : t.background, 2);
		c.rect(kx - half, ky - half, KEY_SIZE, KEY_SIZE, k.selected ? t.primary : curve.color, 2);
	}
}

fn void draw_box(Canvas* c, float[4] box) @private {
	float x = math::min(box[0], box[2]);
	float y = math::min(box[1], box[3]);
	float w = math::abs(box[2] - box[0]);
	float h = math::abs(box[3] - box[1]);
	if (w == 0 && h == 0) return;
	Color edge = c.theme.primary;
	c.rect(x, y, w, h, edge.alpha(40));
	c.rect(x, y, w, 1, edge);
	c.rect(x, y + h - 1, w, 1, edge);
	c.rect(x, y, 1, h, edge);
	c.rect(x + w - 1, y, 1, h, edge);
}

<* Draw the grid, the playhead, the curves, the keys with the selected ones' handles, and the box being dragged. *>
fn void CurveEditor.draw(&self, Canvas* c, CurveView v) {
	draw_grid(c, &v);
	if (v.has_playhead) c.rect(v.playhead, 0, 1, c.height, c.theme.primary);
	foreach (&curve : self.edit.curves) draw_curve(c, &v, curve);
	foreach (&curve : self.edit.curves) draw_keys(c, &v, curve);
	draw_box(c, v.box);
}
