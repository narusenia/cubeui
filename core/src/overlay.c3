// The layout overlay: outlines of every element's layout rect and the frame statistics, toggled with Cmd+Option+I.
module qbui @feat(SAFE_MODE); // DEBUG_TOOLS
import std::collections::list, std::time, flex;

<* With Command and Option held (OVERLAY_MODS), the key that turns the layout overlay on and off. *>
const Key OVERLAY_KEY = (Key)'i';

<* Modifiers that must be held, exactly, with OVERLAY_KEY: Command and Option, as for browser developer tools. *>
const Modifiers OVERLAY_MODS = { .cmd = true, .alt = true };

<* Color of the element outlines in the layout overlay. *>
const Color OVERLAY_COLOR = { 0xff, 0x00, 0xff, 0xc0 };

<* A 1 px outline of the layout rect of every element under `root`, cut like the elements themselves. *>
fn void draw_outlines(Element* root, List{Quad}* out, Clip clip = { }) {
	flex::Rect rect = root.rect;
	push_clipped(
		out,
		{
			.bounds = { rect.x, rect.y, rect.w, rect.h },
			.border_color = to_float(OVERLAY_COLOR),
			.params = { 0, 1, 0, 0 }
		},
		clip
	);

	Clip child_clip = clip;
	if (root.style.scroll) {
		child_clip = intersect(clip, rect, root.style.rounded);
		if (child_clip.rect[2] <= 0 || child_clip.rect[3] <= 0) return;
	}
	for (Element* c = root.first_child; c; c = c.next) draw_outlines(c, out, child_clip);
}

<*
 While the inspector picks, a tint and an outline over the element a press would pick in window `w`; an outline over
 the element whose inspector row the pointer is over.
*>
fn void App.draw_pick(&self, Window* w, List{Quad}* out) {
	if (self.inspector_generation && w.root_index == self.inspector_index) return;
	if (self.inspected) outline_inspected(self, w, out);
	if (!self.picking || !w.hovered) return;
	flex::Rect r = w.hovered.rect;
	Color tint = OVERLAY_COLOR;
	tint.a = 0x30;
	out.push(
		{
			.bounds = { r.x, r.y, r.w, r.h },
			.background = to_float(tint),
			.border_color = to_float(OVERLAY_COLOR),
			.params = { 0, 2, 0, 0 }
		}
	);
}

// A 2 px outline over the element of `inspected` in window `w`, when it shows it.
fn void outline_inspected(App* self, Window* w, List{Quad}* out) @private {
	Window* current = self.window;
	self.window = w;
	Element* root = self.root_tree();
	self.window = current;
	Element* e = root ? find_element(root, self.inspected) : null;
	if (!e) return;
	flex::Rect r = e.rect;
	Color tint = OVERLAY_COLOR;
	tint.a = 0x18;
	out.push(
		{
			.bounds = { r.x, r.y, r.w, r.h },
			.background = to_float(tint),
			.border_color = to_float(OVERLAY_COLOR),
			.params = { 0, 2, 0, 0 }
		}
	);
}

<* The frame statistics in the top-left corner; needs a loaded font. Shows the values of the frame before. *>
fn void App.draw_stats(&self, List{Quad}* out, float scale) {
	if (!self.fonts.loaded) return;

	Element label = {
		.style = { .font_size = 12, .color = { 0xff, 0xff, 0xff, 0xff } },
		.rect = { 4, 4, 400, 20 },
		.text = string::tformat(
			"frame %d  renders %d  quads %d  %.2f ms",
			self.stats.frames,
			self.stats.renders,
			self.stats.quads,
			self.stats.frame_time.to_sec() * 1000
		),
	};
	out.push({ .bounds = { 0, 0, 320, 26 }, .background = { 0, 0, 0, 0.7 } });
	push_text(&label, out, &self.fonts, scale, { });
}

<*
 Toggle the layout overlay on OVERLAY_KEY with OVERLAY_MODS; true when it was that key, which then goes to no entity.
*>
fn bool App.overlay_key(&self, Event event) {
	Modifiers m = event.mods;
	Modifiers want = OVERLAY_MODS;
	if (event.key != OVERLAY_KEY || m.cmd != want.cmd || m.alt != want.alt || m.ctrl != want.ctrl
		|| m.shift != want.shift) {
		return false;
	}
	if (event.kind == KEY_DOWN && !event.repeat) self.overlay = !self.overlay;
	return true;
}
