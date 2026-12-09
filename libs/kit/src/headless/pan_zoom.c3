// A region that shows content at a scale and an offset on each axis, which the wheel zooms and a drag pans, such as a
// graph, a curve editor or a timeline.
module qbui::kit::headless;
import qbui, qbui::entity, std::math;

<*
 One axis of a pan and zoom view: how many view pixels a content unit takes, and which content value is at the view's
 start (its left or top edge). A flipped axis grows toward the start, as a graph's values grow up.
*>
struct ViewAxis {
	double scale; // view pixels per content unit
	double offset; // the content value at the view's start
	double min_scale, max_scale;
	bool flipped; // larger values toward the start: up for y
	bool zooms; // the wheel changes the scale; when false only panning moves it
}

<* Where content value `value` is, in view pixels from the start. *>
fn double ViewAxis.to_view(&self, double value) => (value - self.offset) * axis_step(self);

<* The content value at `at` view pixels from the start. *>
fn double ViewAxis.to_content(&self, double at) => self.offset + at / axis_step(self);

fn double axis_step(ViewAxis* self) @private => self.flipped ? -self.scale : self.scale;

<* Multiply the scale by `factor`, within the limits, keeping the content value at `at` view pixels where it is. *>
fn void ViewAxis.zoom_at(&self, double at, double factor) {
	double value = self.to_content(at);
	self.scale = math::clamp(self.scale * factor, self.min_scale, self.max_scale);
	self.offset = value - at / axis_step(self);
}

<* Move the content by `pixels` view pixels, as a drag does: positive moves it toward the end. *>
fn void ViewAxis.pan(&self, double pixels) => self.offset -= pixels / axis_step(self);

<* Show `from` to `to` in `size` view pixels less `margin` at both ends, at a scale within the limits. *>
fn void ViewAxis.fit(&self, double from, double to, double size, double margin = 0) {
	double room = math::max(size - 2 * margin, 1.0);
	if (to - from > 0) self.scale = math::clamp(room / (to - from), self.min_scale, self.max_scale);
	double middle = (from + to) / 2;
	self.offset = middle - (size / 2) / axis_step(self);
}

<* The lowest and the highest content values in `size` view pixels. *>
fn double[2] ViewAxis.visible(&self, double size) {
	double a = self.to_content(0);
	double b = self.to_content(size);
	return { math::min(a, b), math::max(a, b) };
}

<*
 The step between ruler ticks: the smallest of 1, 2 and 5 times a power of ten that puts ticks at least `spacing`
 view pixels apart at the axis's scale.
*>
fn double ViewAxis.tick_step(&self, double spacing) {
	double least = spacing / self.scale;
	double power = math::pow(10.0, math::floor(math::log10(least)));
	foreach (m : (double[*]) { 1, 2, 5, 10 }) {
		if (power * m >= least * (1 - 1e-9)) return power * m;
	}
	return power * 10;
}

<* The state of a pan and zoom view: its two axes, its size from the last layout and the drag that pans it. *>
struct PanZoom {
	ViewAxis x, y;
	Measure size; // the region's, from the last layout
	bool space; // Space is held while the view has the focus: a left drag pans
	bool panning;
	float last_x, last_y; // the pointer during a pan
}

<*
 A view at `scale` on both axes, starting at content 0, 0. `flip_y` makes y grow up, as on a graph; `zoom_x` and
 `zoom_y` choose which axes the wheel zooms.
*>
fn PanZoom pan_zoom(
	double scale = 1,
	double min_scale = 0.001,
	double max_scale = 1000,
	bool flip_y = false,
	bool zoom_x = true,
	bool zoom_y = true
) {
	return {
		.x = { scale, 0, min_scale, max_scale, false, zoom_x },
		.y = { scale, 0, min_scale, max_scale, flip_y, zoom_y },
	};
}

<* Show the content rectangle from `x0`, `y0` to `x1`, `y1` in the view, `margin` view pixels inside its edges. *>
fn void PanZoom.fit(&self, double x0, double y0, double x1, double y1, double margin = 0) {
	self.x.fit(x0, x1, self.size.w, margin);
	self.y.fit(y0, y1, self.size.h, margin);
}

<* The factor one wheel event scales by: an exponent of its distance, so that zooming in and back out returns. *>
fn double wheel_factor(float distance) @private => math::exp(-(double)distance * 0.0025);

<*
 Zoom the axes that zoom around the pointer with the wheel; one that does not keeps its scale. A horizontal scroll,
 as from a trackpad, pans x.
*>
fn void PanZoom.wheel(&self, Cx* cx, ScrollEvent event) {
	double factor = wheel_factor(event.dy);
	if (self.x.zooms) self.x.zoom_at(event.x, factor);
	if (self.y.zooms) self.y.zoom_at(event.y, factor);
	if (event.dx) self.x.pan(-(double)event.dx);
}

<* Pan with a middle drag, or a left drag while Space is held. *>
fn void PanZoom.use_pointer(&self, Cx* cx, PointerEvent event) {
	switch (event.kind) {
		case POINTER_DOWN:
			if (event.button != qbui::MIDDLE_BUTTON
				&& !(event.button == qbui::LEFT_BUTTON && self.space)) return cx.propagate();
			self.panning = true; // the press already focused the element under it
		case POINTER_MOVE:
			if (!self.panning) return cx.skip_render();
			self.x.pan((double)event.x - self.last_x);
			self.y.pan((double)event.y - self.last_y);
		case POINTER_UP:
			if (!self.panning) return cx.propagate();
			self.panning = false;
		default:
	}
	self.last_x = event.x;
	self.last_y = event.y;
}

<* Note Space going down or up, for panning with a left drag. *>
fn void PanZoom.use_key(&self, Cx* cx, KeyEvent event) {
	if (event.key != Key.SPACE) return cx.propagate();
	if (event.repeat || self.space == event.down) return cx.skip_render();
	self.space = event.down;
}

<*
 Lay out the view of `handle`, an entity made with `pan_zoom`, in `style`: a clipped region that takes the wheel, a
 middle drag and Space with a left drag, and gives the focus to its entity when pressed. The body draws the content
 in a column the size of the region, with the view's `x.to_view` and `y.to_view`, and need draw only what
 `visible` gives. The content's pointer handlers
 get left presses, and pass on the others with `cx.propagate()` so that a middle drag pans; while Space is held a
 layer over the content takes every press.
*>
macro void @pan_zoom(Cx* cx, entity::Handle{PanZoom} handle, Style style = { }; @body(PanZoom* view)) {
	PanZoom* view = handle.get(cx)!!;
	style.clip = true;
	style.measure = &view.size;
	style.focusable = true;
	cx.@div(
		style,
		cx.on_scroll(handle, &PanZoom.wheel),
		cx.on_pointer_down(handle, &PanZoom.use_pointer),
		cx.on_pointer_move(handle, &PanZoom.use_pointer),
		cx.on_pointer_up(handle, &PanZoom.use_pointer),
		cx.on_key_down(handle, &PanZoom.use_key),
		cx.on_key_up(handle, &PanZoom.use_key)
	) {
		// the content takes no room, so that the layer for panning starts where it does and lies over it
		Style content = { .flex = COLUMN, .overlay = true, .w = view.size.w, .h = view.size.h };
		cx.@div(content) {
			@body(view);
		};
		if (view.space || view.panning) {
			Style cover = { .w = view.size.w, .h = view.size.h, .cursor = MOVE };
			cx.box(
				cover,
				cx.on_pointer_down(handle, &PanZoom.use_pointer),
				cx.on_pointer_move(handle, &PanZoom.use_pointer),
				cx.on_pointer_up(handle, &PanZoom.use_pointer)
			);
		}
	};
}

<*
 Run the body for each tick of `axis` in `size` view pixels, at least `spacing` pixels apart: `value` is its content
 value and `at` its place in view pixels. For rulers and grid lines.
*>
macro void @ticks(ViewAxis* axis, double size, double spacing = 60; @body(double value, double at)) {
	double step = axis.tick_step(spacing);
	double[2] seen = axis.visible(size);
	for (double n = math::ceil(seen[0] / step); n * step <= seen[1]; n++) {
		double value = n * step + 0.0; // ceil gives -0 just below 0; adding 0 makes it 0
		@body(value, axis.to_view(value));
	}
}

<* How many decimals show the values of ticks `step` apart. *>
fn int tick_decimals(double step) => math::max(0, (int)math::ceil(-math::log10(step) - 1e-9));
