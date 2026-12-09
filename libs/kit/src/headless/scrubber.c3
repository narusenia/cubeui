// A scrubber: numbers changed by dragging sideways, one value or the axes of a vector; its look is its skin's.
module qbui::kit::headless;
import qbui, qbui::entity, std::math, std::collections::list;

<* How far the pointer moves before a press on a scrubber becomes a drag, in logical pixels. *>
const float SCRUB_THRESHOLD = 3;

<* How much finer a drag or an arrow key moves the value with Shift held, and how much coarser with Alt. *>
const double SCRUB_FINE = 0.1;
const double SCRUB_COARSE = 10;

<* One value of a scrubber, with a short label and its color that name it among several, such as "X" in red. *>
struct ScrubAxis {
	double value;
	String label; // "" = none; the scrubber keeps a copy
	Color color; // marks the axis as the look's `mark` says; zero = the skin's
	Icon icon; // shown before the label; zero = none
}

<* How a skin shows the color of each axis. *>
enum ScrubMark {
	LABEL, // the label is in the axis's color
	BAR, // a bar in the axis's color along the left edge of the axis, with the label muted
	NONE, // no color: the label is muted
}

<* Writes a scrubber's value as it is shown, such as a time code, in place of the number, its decimals and unit. *>
alias ScrubFormat = fn void(double value, DString* out);

<*
 Numbers changed by dragging sideways: one value (`scrubber`) or a row of them for the axes of a vector, such as X, Y
 and Z (`scrubbers`). A drag moves the value by `step` per logical pixel, Shift finer and Alt coarser; Up and Down move
 it by a step while it has the focus. A press without a drag, or Enter, opens a text field to type the value: Enter or
 leaving it takes a number, Escape keeps the old value, and Tab and Shift+Tab go on to the next or previous axis.
 Values stay within `min` and `max` and are rounded to `decimals`. Create it as an entity, place it with
 `cx.view(handle)` and read `value(axis)` in render. It draws what its `skin` draws: the styled kit's `scrubber()` and
 `scrubbers()` give it the kit's look.
*>
struct Scrubber {
	List{ScrubAxis} axes; // at least one
	double min, max;
	double step; // per logical pixel dragged and per arrow key
	int decimals; // shown and kept
	String unit; // shown after the number, such as "px" or "°"; owned
	ScrubFormat format; // null = the number with `decimals` and `unit`
	float width; // of the whole row, in logical pixels; 0 = as wide as its parent lets it grow
	ScrubberSkin skin; // renders it; null = nothing
	ScrubberLookOf look_of; // the look the styled kit's skin draws in, made on each render; null = `kit::scrubber_look`
	int pressed; // the axis a press on which still lasts, or -1
	bool dragging; // that press moved past SCRUB_THRESHOLD
	float pressed_x; // where it went down, from the left of the scrubber, in logical pixels
	double dragged; // the value the drag has reached, before rounding, so slow drags add up
	int editing; // the axis typed in, or -1
	entity::Handle{TextField} input; // while `editing`
	int changed_axis; // the axis of the last `changed` or `committed`
	Kept changed; // sent while the user changes a value; see `on_change`
	Kept committed; // sent when a drag ends or a typed value is taken; see `on_commit`
}

<*
 Send the message of `on` (from `cx.on_click` or `cx.handler`) while the user changes a value, on each step of a drag;
 read `changed_axis` and `value` in the handler. Call it in the render that places the component:
 `self.position.on_change(cx, cx.handler(&Main.moved));`. Values set from code send nothing.
*>
fn void entity::Handle{Scrubber}.on_change(self, Cx* cx, On on) => cx.keep(&self.peek(cx)!!.changed, on);

<*
 Send the message of `on` once a change is done: when a drag ends, or a typed value or an arrow key's step is taken,
 such as to record one undo step for a whole drag. Read `changed_axis` and `value` in the handler.
*>
fn void entity::Handle{Scrubber}.on_commit(self, Cx* cx, On on) => cx.keep(&self.peek(cx)!!.committed, on);

<* How a scrubber renders: an `@scrub_axis` for each axis. *>
alias ScrubberSkin = fn void(Scrubber* self, Cx* cx);

<*
 How the styled kit's skin draws a scrubber: styles of its parts, and how the axes show their colors. The `field` of
 each axis also boxes the text field typed in, so the two take the same place. Make one with the styled kit's
 `scrubber_look` and change the fields that differ.
*>
struct ScrubberLook {
	Style row; // the box around the axes, side by side
	Style field; // one axis, the element that takes the pointer and the focus
	Style divider; // the line between two axes
	Style content; // the row inside a field that holds the tag and the number
	Style tag; // the icon and the label of an axis, together
	Style label; // an axis's label
	Style number; // the box around the number, as with `.grow = 1, .justify = CENTER` to center it in the room left
	Style value; // the number
	ScrubMark mark; // how each axis shows its color
	float bar; // the width of a BAR mark, in logical pixels
}

<* Makes a scrubber's look from the theme, on each render. *>
alias ScrubberLookOf = fn ScrubberLook(Theme* theme);

<*
 A scrubber of one value, without a skin. `step` is how much a logical pixel of a drag and an arrow key move it.
 @require step > 0 && decimals >= 0 && min <= max
*>
fn Scrubber scrubber(
	double value = 0,
	double step = 1,
	int decimals = 0,
	String unit = "",
	double min = -double::inf,
	double max = double::inf,
	float width = 0
) {
	return scrubbers({ { .value = value } }, step, decimals, unit, min, max, width);
}

<*
 A scrubber of the axes `axes` in a row, without a skin; it copies their labels.
 @require axes.len > 0 && step > 0 && decimals >= 0 && min <= max
*>
fn Scrubber scrubbers(
	ScrubAxis[] axes,
	double step = 1,
	int decimals = 0,
	String unit = "",
	double min = -double::inf,
	double max = double::inf,
	float width = 0
) {
	Scrubber s = {
		.min = min,
		.max = max,
		.step = step,
		.decimals = decimals,
		.unit = unit.copy(mem),
		.width = width,
		.pressed = -1,
		.editing = -1,
	};
	s.axes.init(mem);
	foreach (i, axis : axes) {
		s.axes.push({ .label = axis.label.copy(mem), .color = axis.color, .icon = axis.icon });
		s.set(axis.value, i);
	}
	return s;
}

<* Free its labels, unit and messages. A text field open for typing goes with the entity's App. *>
fn void Scrubber.free(&self) {
	foreach (axis : self.axes) axis.label.free(mem);
	self.axes.free();
	self.unit.free(mem);
	self.changed.free();
	self.committed.free();
}

<* The value of `axis`. *>
fn double Scrubber.value(&self, sz axis = 0) => self.axes[axis].value;

<* Set the value of `axis`, kept within `min` and `max` and rounded to `decimals`. Sends nothing. *>
fn void Scrubber.set(&self, double value, sz axis = 0) {
	double scale = math::pow(10.0, (double)self.decimals);
	value = math::round(math::clamp(value, self.min, self.max) * scale) / scale;
	self.axes[axis].value = math::clamp(value, self.min, self.max);
}

<* Append the value of `axis` as it is shown: by `format`, or the number with `decimals` and then `unit`. *>
fn void Scrubber.write(&self, sz axis, DString* out) {
	double value = self.axes[axis].value;
	if (self.format) return self.format(value, out);
	out.appendf("%.*f", self.decimals, value);
	out.append(self.unit);
}

// Set the value as the user moved it, and send the change.
fn bool scrub_to(Scrubber* self, Cx* cx, int axis, double value) @private {
	double before = self.axes[axis].value;
	self.set(value, axis);
	if (self.axes[axis].value == before) return false;
	self.changed_axis = axis;
	cx.send(self.changed);
	return true;
}

fn double scrub_scale(Modifiers mods) @private => mods.shift ? SCRUB_FINE : mods.alt ? SCRUB_COARSE : 1;

<* How far an arrow key moves one axis of a scrubber: `steps` of its step, which may be a fraction. *>
struct ScrubNudge {
	int axis;
	double steps;
}

<* Move an axis by some steps, as Up and Down do, and send the change and its commit. *>
fn void Scrubber.nudge(&self, Cx* cx, ScrubNudge nudge) {
	int axis = nudge.axis;
	if (!scrub_to(self, cx, axis, self.axes[axis].value + nudge.steps * self.step)) return cx.skip_render();
	cx.send(self.committed);
}

<*
 Follow the pointer while the left button is held down on `axis`: past SCRUB_THRESHOLD it drags the value; a release
 before that opens the text field.
*>
fn void Scrubber.use_pointer(&self, Cx* cx, int axis, PointerEvent event) {
	switch {
		case event.kind == POINTER_DOWN && event.button == qbui::LEFT_BUTTON:
			self.pressed = axis;
			self.dragging = false;
			self.pressed_x = event.x;
			self.dragged = self.axes[axis].value;
		case self.pressed != axis:
			cx.skip_render(); // other buttons, and a release of a press that began elsewhere
		case event.kind == POINTER_MOVE:
			if (!self.dragging) {
				if (math::abs(event.x - self.pressed_x) < SCRUB_THRESHOLD) return cx.skip_render();
				self.dragging = true;
				cx.capture_pointer(); // the drag goes on past the edge of the screen
				event.dx = event.x - self.pressed_x; // the first step counts from the press
			}
			self.dragged += (double)event.dx * self.step * scrub_scale(event.mods);
			self.dragged = math::clamp(self.dragged, self.min, self.max); // dragging back turns at once at a bound
			if (!scrub_to(self, cx, axis, self.dragged)) cx.skip_render();
		case event.kind == POINTER_UP && event.button == qbui::LEFT_BUTTON:
			self.pressed = -1;
			if (self.dragging) {
				self.dragging = false;
				self.changed_axis = axis;
				cx.send(self.committed);
			} else {
				self.start_typing(cx, axis);
			}
		default:
			cx.skip_render();
	}
}

<* Open a text field over `axis` holding its number, all selected, and give it the focus. *>
fn void Scrubber.start_typing(&self, Cx* cx, int axis) {
	if (self.editing >= 0) close_input(self, cx, true);
	TextField field = text_field(string::tformat("%.*f", self.decimals, self.axes[axis].value));
	field.anchor = 0; // all selected, so typing replaces it
	self.input = entity::create(cx, field);
	self.editing = axis;
	cx.focus(self.input);
}

<*
 Close the text field: with `keep`, take its text as the value when it is a number, with or without the unit after it,
 and send the change and its commit. The focus goes back to the scrubber.
*>
fn void Scrubber.stop_typing(&self, Cx* cx, bool keep) {
	if (self.editing < 0) return cx.skip_render();
	close_input(self, cx, keep);
	cx.focus_self();
}

<* The text field of `axis` lost the focus, such as to a press elsewhere: take its value and leave the focus there. *>
fn void Scrubber.left_input(&self, Cx* cx, int axis) {
	if (self.editing != axis) return cx.skip_render(); // already closed, or another axis is typed in now
	close_input(self, cx, true);
}

<* Take the typed value and type in the axis `by` away, or give the focus back after the last one. *>
fn void Scrubber.type_next(&self, Cx* cx, int by) {
	if (self.editing < 0) return cx.skip_render(); // Enter closed the field in the same batch of keys
	int next = self.editing + by;
	close_input(self, cx, true);
	if (next >= 0 && next < self.axes.len()) return self.start_typing(cx, next);
	cx.focus_self();
}

fn void close_input(Scrubber* self, Cx* cx, bool keep) @private {
	int axis = self.editing;
	self.editing = -1;
	String text = self.input.get(cx)!!.text().trim();
	if (self.unit.len && text.ends_with(self.unit)) text = text[:text.len - self.unit.len].trim();
	if (keep) {
		if (try value = text.to_double()) {
			if (scrub_to(self, cx, axis, value)) cx.send(self.committed);
		}
	}
	(void)self.input.release(cx);
	self.input = { };
}

fn void Scrubber.render(&self, Cx* cx) {
	if (self.skin) return self.skin(self, cx);
	cx.box();
}

<*
 The element of one axis in a scrubber's skin, with `style`: it takes the focus, drags the value or opens typing when
 pressed, and moves the value with Up and Down (Shift finer, Alt coarser) and opens typing with Enter. While the axis
 is typed in, it holds the text field in place of the body, with `style` as its box. Call it from the scrubber's skin,
 which renders as the scrubber, once for each axis.
*>
macro void @scrub_axis(Cx* cx, Scrubber* scrubber, int axis, Style style; @body()) {
	if (scrubber.editing == axis) {
		cx.@div(
			{ .grow = style.grow, .w = style.w },
			cx.on_key("enter", &Scrubber.stop_typing, true),
			cx.on_key("escape", &Scrubber.stop_typing, false),
			cx.on_key("tab", &Scrubber.type_next, 1),
			cx.on_key("shift+tab", &Scrubber.type_next, -1),
			cx.on_blur(&Scrubber.left_input, axis)
		) {
			TextField* field = scrubber.input.get(cx)!!;
			field.look.own_box = true;
			field.look.box = style; // so the field takes the axis's place
			field.look.box.takes_tab = true; // Tab goes on to the next axis
			cx.view(scrubber.input);
		};
		return;
	}
	style.focusable = true;
	if (style.cursor == DEFAULT) style.cursor = EW_RESIZE;
	cx.@div(
		style,
		cx.on_pointer_down(&Scrubber.use_pointer, axis),
		cx.on_pointer_move(&Scrubber.use_pointer, axis),
		cx.on_pointer_up(&Scrubber.use_pointer, axis),
		cx.on_key("up", &Scrubber.nudge, (ScrubNudge) { axis, 1 }),
		cx.on_key("down", &Scrubber.nudge, (ScrubNudge) { axis, -1 }),
		cx.on_key("shift+up", &Scrubber.nudge, (ScrubNudge) { axis, SCRUB_FINE }),
		cx.on_key("shift+down", &Scrubber.nudge, (ScrubNudge) { axis, -SCRUB_FINE }),
		cx.on_key("alt+up", &Scrubber.nudge, (ScrubNudge) { axis, SCRUB_COARSE }),
		cx.on_key("alt+down", &Scrubber.nudge, (ScrubNudge) { axis, -SCRUB_COARSE }),
		cx.on_key("enter", &Scrubber.start_typing, axis)
	) {
		@body();
	};
}
