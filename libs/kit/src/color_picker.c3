// A color picker, with a saturation and value square, hue and alpha strips, a hex field and channel scrubbers, and a
// gradient editor whose stops are added, moved and removed on a strip of the gradient.
module qbui::kit;
import qbui, qbui::entity, std::math;

alias Hsva = headless::Hsva;

const float STRIP_H = 12; // the hue and alpha strips' height
const float MARK = 12; // the ring on the square, and the stops' marks

<* A part of a color picker that a drag changes. *>
enum ColorPart {
	NONE,
	SQUARE, // saturation along x, value up
	HUE,
	ALPHA,
}

<*
 A color picker: an entity that edits a color as hue, saturation, value and alpha, shown inline. A drag on the square
 sets saturation and value, on the strips hue and alpha; the hex field and the R, G, B and A scrubbers set the color
 too, and follow the others. Make one with `color_picker`; learn of changes with `on_change` and read `color()`.
*>
struct ColorPicker {
	Hsva hsva;
	float size; // the square's side and the strips' width
	entity::Handle{TextField} hex;
	entity::Handle{Scrubber} channels;
	ColorPart held;
	Kept changed; // see `on_change`
}

<* A picker of `color` whose square is `size` pixels; `ctx` is the App or a Cx, to create its field and scrubbers. *>
macro ColorPicker color_picker(ctx, Color color, float size = 180) {
	ColorPicker p = { .hsva = headless::hsva_of(color), .size = size };
	p.hex = entity::create(ctx, text_field(headless::hex_of(color), width: 96));
	ScrubAxis[4] axes = {
		{ .value = color.r, .label = "R" },
		{ .value = color.g, .label = "G" },
		{ .value = color.b, .label = "B" },
		{ .value = color.a, .label = "A" },
	};
	p.channels = entity::create(ctx, scrubbers(axes[..], 1, 0, "", 0, 255));
	return p;
}

<* Send the message of `on` when the user changes the color. *>
fn void entity::Handle{ColorPicker}.on_change(self, Cx* cx, On on) => cx.keep(&self.peek(cx)!!.changed, on);

<* The color being edited. *>
fn Color ColorPicker.color(&self) => self.hsva.color();

<* Free the message it sends. *>
fn void ColorPicker.free(&self) => self.changed.free();

// Show the color in the hex field and the scrubbers, which `skip` leaves as the user typed them.
fn void show_color(ColorPicker* self, App* app, bool skip_hex = false, bool skip_channels = false) @private {
	Color c = self.color();
	if (!skip_hex) {
		self.hex.get(app)!!.set_text(headless::hex_of(c));
		self.hex.notify(app);
	}
	if (!skip_channels) {
		Scrubber* s = self.channels.get(app)!!;
		foreach (i, v : (char[4]) { c.r, c.g, c.b, c.a }) s.set(v, i);
		self.channels.notify(app);
	}
}

<* Set the color from code, in the App `app`; it sends nothing. *>
fn void ColorPicker.set(&self, App* app, Color c) {
	self.hsva.set_color(c);
	show_color(self, app);
}

<* Take the color typed in the hex field once it reads as one. *>
fn void ColorPicker.hex_changed(&self, Cx* cx) {
	Color? c = headless::parse_hex(self.hex.peek(cx)!!.text());
	if (catch c) return cx.skip_render();
	self.hsva.set_color(c);
	show_color(self, cx.app, skip_hex: true);
	cx.send(self.changed);
}

<* Take the color of the channel scrubbers. *>
fn void ColorPicker.channels_changed(&self, Cx* cx) {
	Scrubber* s = self.channels.peek(cx)!!;
	char[4] v;
	for (sz i = 0; i < 4; i++) v[i] = (char)math::clamp((int)math::round(s.value(i)), 0, 255);
	self.hsva.set_color({ v[0], v[1], v[2], v[3] });
	show_color(self, cx.app, skip_channels: true);
	cx.send(self.changed);
}

// Set the part `part` from the pointer at `x`, `y` in it.
fn void pick(ColorPicker* self, ColorPart part, float x, float y) @private {
	float fx = math::clamp(x / self.size, 0f, 1f);
	switch (part) {
		case SQUARE:
			self.hsva.s = fx;
			self.hsva.v = 1 - math::clamp(y / self.size, 0f, 1f);
		case HUE:
			self.hsva.h = fx * 360;
		case ALPHA:
			self.hsva.a = fx;
		default:
	}
}

<* Follow the pointer with the part `part` while the left button is held down on it. *>
fn void ColorPicker.use_pointer(&self, Cx* cx, ColorPart part, PointerEvent e) {
	switch (e.kind) {
		case POINTER_DOWN:
			if (e.button != qbui::LEFT_BUTTON) return cx.propagate();
			self.held = part;
		case POINTER_UP:
			if (self.held == NONE) return cx.skip_render();
			pick(self, self.held, e.x, e.y);
			self.held = NONE;
			show_color(self, cx.app);
			cx.send(self.changed);
			return;
		case POINTER_MOVE:
			if (self.held == NONE) return cx.skip_render();
		default:
			return;
	}
	pick(self, self.held, e.x, e.y);
	show_color(self, cx.app);
	cx.send(self.changed);
}

<* Draw the hue strip: every hue from left to right. *>
fn void draw_hue(Canvas* c, float radius) {
	for (float x = 0; x < c.width; x += 1) {
		Hsva h = { x / c.width * 360, 1, 1, 1 };
		c.rect(x, 0, 1.5f, c.height, h.color());
	}
}

<* Draw the alpha strip: `color` from clear to opaque over a checkerboard. *>
fn void draw_alpha(Canvas* c, Color color) {
	float cell = c.height / 2;
	for (float x = 0; x < c.width; x += cell) {
		for (int row = 0; row < 2; row++) {
			bool dark = ((int)(x / cell) + row) % 2 == 1;
			c.rect(x, row * cell, cell, cell, dark ? qbui::rgb(0xbbbbbb) : qbui::rgb(0xffffff));
		}
	}
	for (float x = 0; x < c.width; x += 1) {
		Color step = color;
		step.a = (char)math::round(x / c.width * 255);
		c.rect(x, 0, 1.5f, c.height, step);
	}
}

fn void strip_mark(Cx* cx, float at) @private {
	Style mark = {
		.overlay = true,
		.x = at - 3,
		.y = -2,
		.w = 6,
		.h = STRIP_H + 4,
		.rounded = 3,
		.border = 2,
		.border_color = qbui::rgb(0xffffff),
		.shadow = { .blur = 2, .color = { 0, 0, 0, 120 } },
	};
	cx.box(mark);
}

<* Draw the square, the strips, the hex field and the scrubbers. *>
fn void ColorPicker.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	self.hex.on_change(cx, cx.handler(&ColorPicker.hex_changed));
	self.channels.on_change(cx, cx.handler(&ColorPicker.channels_changed));
	Color opaque = self.color();
	opaque.a = 255;
	Hsva pure = { self.hsva.h, 1, 1, 1 };

	cx.@div({ .flex = COLUMN, .gap = t.space * 2, .w = self.size + 150 }) {
		Style square = { .w = self.size, .h = self.size, .rounded = t.radius.sm, .bg = pure.color() };
		cx.@div(
			square,
			cx.on_pointer_down(&ColorPicker.use_pointer, ColorPart.SQUARE),
			cx.on_pointer_move(&ColorPicker.use_pointer, ColorPart.SQUARE),
			cx.on_pointer_up(&ColorPicker.use_pointer, ColorPart.SQUARE)
		) {
			Color white = qbui::rgb(0xffffff);
			Color clear_white = white.alpha(0);
			Color black = qbui::rgb(0);
			Style whiten = { .overlay = true, .w = self.size, .h = self.size, .rounded = t.radius.sm };
			whiten.bg_gradient = qbui::linear_gradient(90, { { white, 0 }, { clear_white, 1 } });
			cx.box(whiten);
			Style darken = whiten;
			darken.bg_gradient = qbui::linear_gradient(0, { { black, 0 }, { black.alpha(0), 1 } });
			cx.box(darken);
			Style ring = {
				.overlay = true,
				.x = self.hsva.s * self.size - MARK / 2,
				.y = (1 - self.hsva.v) * self.size - MARK / 2,
				.w = MARK,
				.h = MARK,
				.rounded = MARK / 2,
				.border = 2,
				.border_color = white,
				.shadow = { .blur = 2, .color = { 0, 0, 0, 120 } },
			};
			cx.box(ring);
		};
		foreach (part : (ColorPart[2]) { HUE, ALPHA }) {
			cx.@div(
				{ .w = self.size, .h = STRIP_H },
				cx.on_pointer_down(&ColorPicker.use_pointer, part),
				cx.on_pointer_move(&ColorPicker.use_pointer, part),
				cx.on_pointer_up(&ColorPicker.use_pointer, part)
			) {
				Style strip = { .overlay = true, .w = self.size, .h = STRIP_H, .rounded = STRIP_H / 2, .clip = true };
				cx.@div(strip) {
					if (part == HUE) {
						cx.canvas({ .grow = 1 }, &draw_hue, 0f);
					} else {
						cx.canvas({ .grow = 1 }, &draw_alpha, opaque);
					}
				};
				strip_mark(cx, (part == HUE ? self.hsva.h / 360 : self.hsva.a) * self.size);
			};
		}
		cx.@div({ .flex = ROW, .gap = t.space * 2, .align = CENTER }) {
			cx.box(
				{ .w = 24, .h = 24, .rounded = t.radius.sm, .bg = self.color(), .border = 1, .border_color = t.border }
			);
			cx.view(self.hex);
		};
		cx.view(self.channels);
	};
}

<*
 A gradient editor: an entity that shows `gradient` along a strip, with a mark below for each stop. A click on the
 strip adds a stop in the color the gradient has there; a drag moves a stop, keeping them in order, and a drag off
 the strip, or Delete, removes it. The app colors the selected stop, such as from a color picker, with `set_color`.
 Make one with `gradient_editor`; learn of changes with `on_change`.
*>
struct GradientEditor {
	Gradient gradient;
	float width;
	int selected; // the stop the marks show as selected
	bool dragging;
	bool off; // the drag has left the strip: the stop goes when it is let go
	Kept changed; // see `on_change`
}

<* An editor of `gradient`, `width` pixels wide. *>
fn GradientEditor gradient_editor(Gradient gradient, float width = 240) => { .gradient = gradient, .width = width };

<* Send the message of `on` when the user adds, moves, removes or selects a stop. *>
fn void entity::Handle{GradientEditor}.on_change(self, Cx* cx, On on) => cx.keep(&self.peek(cx)!!.changed, on);

<* Free the message it sends. *>
fn void GradientEditor.free(&self) => self.changed.free();

<* The selected stop's color. *>
fn Color GradientEditor.color(&self) => self.gradient.stops[self.selected].color;

<* Color the selected stop; it sends nothing. *>
fn void GradientEditor.set_color(&self, Color c) => self.gradient.stops[self.selected].color = c;

const float GRADIENT_STRIP_H = 24;
const float GRADIENT_OFF = 30; // how far below or above the strip a dragged stop is taken off

<* Add, select, move and remove stops with the left button. *>
fn void GradientEditor.use_pointer(&self, Cx* cx, PointerEvent e) {
	// the strip and the marks lie inside the focus border
	e.x -= 1;
	e.y -= 1;
	float inner = self.width - 2;
	float at = e.x / inner;
	switch (e.kind) {
		case POINTER_DOWN:
			if (e.button != qbui::LEFT_BUTTON) return cx.propagate();
			int near = -1;
			for (int i = 0; i < self.gradient.count; i++) {
				if (math::abs(self.gradient.stops[i].at * inner - e.x) <= MARK / 2) near = i;
			}
			if (near < 0 && e.y < GRADIENT_STRIP_H) {
				if (try added = headless::gradient_add_stop(&self.gradient, at)) near = added;
			}
			if (near < 0) return cx.skip_render();
			self.selected = near;
			self.dragging = true;
			self.off = false;
			cx.send(self.changed);
		case POINTER_MOVE:
			if (!self.dragging) return cx.skip_render();
			self.off = self.gradient.count > 2 && (e.y < -GRADIENT_OFF || e.y > GRADIENT_STRIP_H + MARK + GRADIENT_OFF);
			self.selected = headless::gradient_move_stop(&self.gradient, self.selected, at);
			cx.send(self.changed);
		case POINTER_UP:
			if (!self.dragging) return cx.skip_render();
			self.dragging = false;
			if (!self.off) return;
			self.off = false;
			headless::gradient_remove_stop(&self.gradient, self.selected);
			self.selected = math::min(self.selected, self.gradient.count - 1);
			cx.send(self.changed);
		default:
	}
}

<* Remove the selected stop with Delete or Backspace, unless two are left. *>
fn void GradientEditor.use_key(&self, Cx* cx, KeyEvent e) {
	if (e.key != Key.DELETE && e.key != Key.BACKSPACE) return cx.propagate();
	if (!headless::gradient_remove_stop(&self.gradient, self.selected)) return cx.skip_render();
	self.selected = math::min(self.selected, self.gradient.count - 1);
	cx.send(self.changed);
}

<* Draw the strip of the gradient from left to right, and a mark for each stop below it. *>
fn void GradientEditor.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	Style area = { .flex = COLUMN, .w = self.width, .focusable = true, .rounded = t.radius.sm };
	area.border = 1;
	area.border_color = { };
	area.focused = { .border_color = t.focus };
	cx.@div(
		area,
		cx.on_pointer_down(&GradientEditor.use_pointer),
		cx.on_pointer_move(&GradientEditor.use_pointer),
		cx.on_pointer_up(&GradientEditor.use_pointer),
		cx.on_key_down(&GradientEditor.use_key)
	) {
		Gradient across = self.gradient;
		across.kind = LINEAR;
		across.angle = 90;
		cx.box({ .h = GRADIENT_STRIP_H, .rounded = t.radius.sm, .bg_gradient = across, .cursor = CROSSHAIR });
		cx.@div({ .h = MARK + 2 }) {
			for (int i = 0; i < self.gradient.count; i++) {
				GradientStop* s = &self.gradient.stops[i];
				bool selected = i == self.selected;
				Color color = s.color;
				if (selected && self.off) color = color.alpha(60);
				Style mark = {
					.overlay = true,
					.x = s.at * (self.width - 2) - MARK / 2, // inside the focus border
					.y = 2,
					.w = MARK,
					.h = MARK,
					.rounded = 2,
					.bg = color,
					.border = selected ? 2 : 1,
					.border_color = selected ? t.text : t.border,
					.cursor = EW_RESIZE,
				};
				cx.box(mark);
			}
		};
	};
}
