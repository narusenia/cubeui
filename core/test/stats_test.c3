module cubeui::stats_test @test;
import cubeui, cubeui::entity, text;

// Hands out a fixed list of events one at a time, then QUIT.
struct Script (Backend) {
	Event[] events;
	int next;
	bool handed;
}

fn bool Script.next_event(&self, Event* event, long wait_ms) @dynamic {
	// look empty between events, so the loop gets to draw
	if (!wait_ms && self.handed) {
		self.handed = false;
		return false;
	}

	self.handed = true;
	*event = self.next < self.events.len ? self.events[self.next++] : { .kind = QUIT };
	return true;
}

fn float[<2>] Script.size(&self) @dynamic => { 200, 100 };

fn float Script.scale(&self) @dynamic => 1;

fn void Script.draw(&self, Color clear, Quad[] quads, text::Atlas* glyphs, Images* images) @dynamic {
}

fn void Script.set_window_area(&self, WindowAreaFn area, void* data) @dynamic {
}

fn void Script.set_cursor(&self, Cursor cursor) @dynamic {
}

fn void Script.set_redraw(&self, RedrawFn redraw, void* data) @dynamic {
}

// A 100 px wide box on the left that changes color under the pointer.
struct Page {
	int unused;
}

fn void Page.render(&self, Cx* cx) {
	cx.@div({ }) {
		cx.@div({ .w = 100, .bg = cubeui::rgb(0x336699), .hover = { .bg = cubeui::rgb(0x6699cc) } }) {
		};
	};
}

macro Stats run(Event[] events) {
	App app;
	app.init(mem);
	defer app.free();
	entity::create{Page}(&app, { });

	Script script = { .events = events };
	app.run(&script);
	return app.stats;
}

fn void nothing_is_drawn_again_while_nothing_changes() {
	Stats stats = run(
		{
			{ .kind = POINTER_MOVE, .x = 150, .y = 10 },
			{ .kind = POINTER_MOVE, .x = 160, .y = 20 },
			{ .kind = KEY_DOWN, .key = (Key)'a' }, // Page has no key method
			{ .kind = SCROLL, .x = 150, .y = 10, .dy = 10 }, // and no scroll region
		}
	);

	test::eq(stats.frames, (ulong)1);
	test::eq(stats.renders, (ulong)1);
	test::eq(stats.quads, 1);
}

fn void hovering_another_element_draws_a_frame_without_rendering() {
	Stats stats = run(
		{
			{ .kind = POINTER_MOVE, .x = 150, .y = 10 }, // before the first frame: nothing is hovered yet
			{ .kind = POINTER_MOVE, .x = 50, .y = 10 },
		}
	);

	test::eq(stats.frames, (ulong)2);
	test::eq(stats.renders, (ulong)1);
}

fn void the_overlay_key_draws_a_frame() {
	Stats stats = run(
		{
			{ .kind = KEY_DOWN, .key = (Key)'i', .mods = { .cmd = true, .alt = true } },
			{ .kind = KEY_DOWN, .key = (Key)'i', .mods = { .cmd = true, .alt = true } },
		}
	);

	test::eq(stats.frames, (ulong)2); // the first key is handled before the first frame
	test::eq(stats.renders, (ulong)1);
}

fn void Script.set_text_input(&self, bool on, float[4] caret) @dynamic {
}

fn void Script.set_clipboard(&self, String text) @dynamic {
}

fn void Script.wake(&self) @dynamic {
}

fn bool Script.dark(&self) @dynamic => false;

fn String Script.clipboard(&self, Allocator allocator) @dynamic => "";
