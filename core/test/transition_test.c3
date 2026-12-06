module qbui::transition_test_support;
import qbui, qbui::entity, std::time;

const Transition LINEAR_100 = { .duration = 100 * time::MS, .ease = ease::LINEAR, .layout = true };

// A box that is wide and white, or narrow and black, after a spacer of `before` px.
struct Box {
	bool wide;
	float before;
	Scroll scroll;
}

fn void Box.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN, .align = START, .scroll = &self.scroll, .h = 100 }) {
		cx.@div({ .h = self.before }) {
		};
		cx.@div(
			{
				.w = self.wide ? 200 : 100,
				.h = 20,
				.bg = self.wide ? qbui::rgb(0xffffff) : qbui::rgb(0x000000),
				.hover = { .bg = qbui::rgb(0xff0000) },
				.transition = LINEAR_100
			}
		) {
			cx.@div({ .w = 10, .h = 10 }) {
			};
		};
		cx.@div({ .h = 200 }) {
		};
	};
}

// Two keyed rows, in either order.
struct Rows {
	bool swapped;
}

fn void Rows.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN }) {
		foreach (i : (ulong[]) { 1, 2 }) {
			ulong key = self.swapped ? 3 - i : i;
			cx.@div({ .h = (float)key * 10, .key = key, .transition = LINEAR_100 }) {
			};
		}
	};
}

// A box that changes width and color, with a transition of its colors only.
struct Tinted {
	bool wide;
}

fn void Tinted.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN, .align = START }) {
		cx.@div(
			{
				.w = self.wide ? 200 : 100,
				.h = 20,
				.bg = self.wide ? qbui::rgb(0xffffff) : qbui::rgb(0x000000),
				.transition = { .duration = 100 * time::MS, .ease = ease::LINEAR }
			}
		) {
		};
	};
}

// A box with a layout transition inside another, after a spacer; with `twins`, two rows sharing one key.
struct Nest {
	float before;
	bool twins;
}

fn void Nest.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN, .align = START }) {
		cx.@div({ .h = self.before }) {
		};
		cx.@div({ .flex = COLUMN, .py = 10, .w = 50, .transition = LINEAR_100 }) {
			cx.@div({ .w = 10, .h = 10, .transition = LINEAR_100 }) {
			};
		};
		if (self.twins) {
			foreach (h : (float[]) { 10, 20 }) {
				cx.@div({ .w = 10, .h = h, .key = 7, .bg = qbui::rgb(0xffffff), .transition = LINEAR_100 }) {
				};
			}
		}
	};
}

// A box whose gradient turns from 0 to 90 degrees and from black to white when `turned`.
struct Turning {
	bool turned;
}

fn void Turning.render(&self, Cx* cx) {
	GradientStop[2] stops = {
		{ self.turned ? qbui::rgb(0xffffff) : qbui::rgb(0x000000), 0 },
		{ qbui::rgb(0x000000), 1 }
	};
	cx.@div({ .flex = COLUMN, .align = START }) {
		cx.@div(
			{
				.w = 20,
				.h = 20,
				.bg_gradient = qbui::linear_gradient(self.turned ? 90 : 0, stops[..]),
				.transition = LINEAR_100
			}
		) {
		};
	};
}

module qbui::transition_test @test;
import qbui, qbui::entity, qbui::transition_test_support, qbui::stub, std::time;

// Render, lay out at 300 x 200 and run transitions at `ms`, as a window's draw does; the root element.
macro Element* @show(App* app, int ms) {
	if (!app.window.pointer_x) app.window.pointer_x = 1000; // away from everything unless a test puts it somewhere
	app.set_time(ms * time::MS);
	app.frame();
	Element* root = app.root_tree();
	qbui::layout(root, 300, 200, tmem);
	app.run_transitions(root);
	return root;
}

fn void size_and_color_move_over_the_transition() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Box} h = entity::create(&app, (Box) { });

	@pool() {
		Element* box = @show(&app, 0).first_child.next;
		test::eq(box.rect.w, 100); // first seen: no motion
		test::@check(!app.needs_frame());

		h.get(&app)!!.wide = true;
		app.entities.slots[h.index].dirty = true;
		box = @show(&app, 10).first_child.next;
		test::eq(box.rect.w, 100);
		box = @show(&app, 60).first_child.next;
		test::eq(box.rect.w, 150);
		test::eq(box.look.bg.r, 128);
		test::@check(app.needs_frame());
		box = @show(&app, 110).first_child.next;
		test::eq(box.rect.w, 200);
		test::eq(box.look.bg.r, 255);
		test::@check(!app.needs_frame(), "the transition ended, so no more frames");
	};
}

fn void position_moves_with_the_children_but_scrolling_does_not() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Box} h = entity::create(&app, (Box) { });

	@pool() {
		@show(&app, 0);
		h.get(&app)!!.before = 40;
		app.entities.slots[h.index].dirty = true;
		@show(&app, 0);
		Element* box = @show(&app, 50).first_child.next;
		test::eq(box.rect.y, 20);
		test::eq(box.first_child.rect.y, 20); // carried along

		h.get(&app)!!.scroll.y = 30;
		app.entities.slots[h.index].dirty = true;
		box = @show(&app, 100).first_child.next;
		test::eq(box.rect.y, 10); // 40 down, 30 scrolled, at once
	};
}

fn void hover_colors_move_too() {
	App app;
	app.init(mem);
	defer app.free();
	entity::create{Box}(&app, { });

	@pool() {
		@show(&app, 0);
		app.window.pointer_x = 10; // over the box
		app.window.pointer_y = 10;
		@show(&app, 0);
		Element* box = @show(&app, 50).first_child.next;
		test::eq(box.look.bg.r, 128);
		test::eq(box.style.bg.r, 0); // the style stays as rendered
	};
}

fn void keyed_rows_slide_to_their_new_places() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Rows} h = entity::create(&app, (Rows) { });

	@pool() {
		@show(&app, 0);
		h.get(&app)!!.swapped = true;
		app.entities.slots[h.index].dirty = true;
		@show(&app, 0);
		Element* root = @show(&app, 50);
		Element* second = root.first_child; // h 20 now, moving from y 10 to 0
		Element* first = second.next; // h 10 now, moving from y 0 to 20
		test::eq(second.style.key, (ulong)2);
		test::eq(second.rect.y, 5);
		test::eq(first.rect.y, 10);
		test::eq(app.window.moving.len(), 2);
	};
}

fn void without_layout_only_colors_move() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Tinted} h = entity::create(&app, (Tinted) { });

	@pool() {
		@show(&app, 0);
		h.get(&app)!!.wide = true;
		app.entities.slots[h.index].dirty = true;
		@show(&app, 0);
		Element* box = @show(&app, 50).first_child;
		test::eq(box.rect.w, 200); // at once
		test::eq(box.look.bg.r, 128);
	};
}

fn void a_nested_layout_transition_moves_with_its_parent_once() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Nest} h = entity::create(&app, (Nest) { });

	@pool() {
		@show(&app, 0);
		h.get(&app)!!.before = 100;
		app.entities.slots[h.index].dirty = true;
		@show(&app, 0);
		Element* parent = @show(&app, 50).first_child.next;
		test::eq(parent.rect.y, 50);
		test::eq(parent.first_child.rect.y, 60); // 10 below its parent, as laid out
	};
}

fn void elements_sharing_a_key_do_not_keep_frames_coming() {
	App app;
	app.init(mem);
	defer app.free();
	entity::create{Nest}(&app, { .twins = true });

	@pool() {
		@show(&app, 0);
		@show(&app, 10);
		test::@check(!app.needs_frame());
	};
}

fn void an_element_seen_once_asks_for_no_more_frames() {
	App app;
	app.init(mem);
	defer app.free();
	entity::create{Nest}(&app, { });

	@pool() {
		@show(&app, 0);
		@show(&app, 50);
		test::@check(!app.needs_frame());
	};
}

fn void presets_splat_into_a_transition() {
	Transition t = { ...transition::SMOOTH, .layout = true };
	test::eq((long)t.duration, (long)qbui::ms(250));
	test::@check(t.layout);
	test::eq((long)transition::QUICK.duration, 150_000);
	long n = 30;
	test::eq((long)qbui::ms(n), 30_000); // a runtime value too
}

fn void a_second_window_leaves_the_transitions_of_the_first_running() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Rows} h = entity::create(&app, (Rows) { });
	Stub one = { .number = 1 };
	Stub two = { .number = 2 };
	Window* first = app.add_window(&one, h.index, h.generation);
	Window* second = app.add_window(&two, h.index, h.generation);
	app.window = first;

	@pool() {
		@show(&app, 0);
		h.get(&app)!!.swapped = true;
		app.entities.slots[h.index].dirty = true;
		@show(&app, 0);
		app.window = second;
		app.run_transitions(app.root_tree());
		app.window = first;
		test::eq(first.moving.len(), 2);
		test::@check(first.transitions_running);
	};
}

fn void gradient_angles_and_stops_move_over_the_transition() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Turning} h = entity::create(&app, (Turning) { });

	@pool() {
		@show(&app, 0);
		h.get(&app)!!.turned = true;
		app.entities.slots[h.index].dirty = true;
		@show(&app, 10);
		Element* box = @show(&app, 60).first_child;
		test::eq(box.look.gradient.angle, 45);
		test::eq(box.look.gradient.stops[0].color.r, 128);
		box = @show(&app, 110).first_child;
		test::eq(box.look.gradient.angle, 90);
	};
}
