// The layout overlay: outlines of every element's layout rect and the frame statistics, toggled with Cmd+Option+I.
module cubeui @feat(SAFE_MODE); // DEBUG_TOOLS
import std::collections::list, std::time, flex;

<* With Command and Option held (OVERLAY_MODS), the key that turns the layout overlay on and off. *>
const Key OVERLAY_KEY = (Key)'i';

<* Modifiers that must be held, exactly, with OVERLAY_KEY: Command and Option, as for browser developer tools. *>
const Modifiers OVERLAY_MODS = { .cmd = true, .alt = true };

<* Color of the element outlines in the layout overlay. *>
const Color OVERLAY_COLOR = { 0xff, 0x00, 0xff, 0xc0 };

<* A 1 px outline of the layout rect of every element under `root`, cut like the elements themselves. *>
fn void draw_outlines(Element* root, List{Quad}* out, float[4] clip = { }) {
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

	float[4] child_clip = clip;
	if (root.style.scroll) {
		child_clip = intersect(clip, { rect.x, rect.y, rect.w, rect.h });
		if (child_clip[2] <= 0 || child_clip[3] <= 0) return;
	}
	for (Element* c = root.first_child; c; c = c.next) draw_outlines(c, out, child_clip);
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
