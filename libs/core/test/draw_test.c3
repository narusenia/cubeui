module qbui::draw_test @test;
import qbui, qbui::entity, std::collections::list;

fn void shadows_come_before_their_element() {
	Element child = {
		.style = {
			.bg = qbui::rgb(0xffffff),
			.rounded = 6,
			.shadow = { .y = 4, .blur = 8, .color = { 0, 0, 0, 255 } }
		},
		.rect = { 10, 20, 30, 40 }
	};
	Element root = {
		.style = { .bg = qbui::rgb(0x000000), .border = 2, .border_color = qbui::rgb(0xff0000) },
		.rect = { 0, 0, 100, 100 },
		.first_child = &child
	};

	@pool() {
		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(&root, &quads);

		test::eq(quads.len(), 3);
		test::eq(quads[0].params[1], 2); // root border width
		test::eq(quads[0].border_color[0], 1); // red
		test::eq(quads[1].bounds[1], 24); // shadow moved down by 4
		test::eq(quads[1].params[2], 8); // shadow blur
		test::eq(quads[2].bounds[0], 10);
		test::eq(quads[2].params[0], 6); // corner radius
	};
}

fn void fade_multiplies_down_the_tree() {
	Element grandchild = { .style = { .bg = qbui::rgb(0x00ff00) }, .rect = { 0, 0, 5, 5 } };
	Element child = {
		.style = { .bg = qbui::rgb(0xffffff), .fade = 0.5 },
		.rect = { 0, 0, 10, 10 },
		.first_child = &grandchild
	};
	grandchild.parent = &child;
	Element gone = { .style = { .bg = qbui::rgb(0xffffff), .fade = 1 }, .rect = { 0, 0, 10, 10 } };
	child.next = &gone;
	Element root = {
		.style = { .bg = qbui::rgb(0x000000), .border = 2, .border_color = qbui::rgb(0xff0000), .fade = 0.5 },
		.rect = { 0, 0, 100, 100 },
		.first_child = &child
	};

	@pool() {
		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(&root, &quads);

		test::eq(quads.len(), 3); // a fully faded element draws nothing
		test::eq(quads[0].background[3], 0.5);
		test::eq(quads[0].border_color[3], 0.5);
		test::eq(quads[1].background[3], 0.25);
		test::eq(quads[2].background[3], 0.25); // children fade with their parent
	};
}

fn void clip_cuts_children_to_the_element() {
	Element child = { .style = { .bg = qbui::rgb(0xffffff) }, .rect = { 0, 0, 50, 50 } };
	Element root = { .style = { .clip = true, .rounded = 4 }, .rect = { 10, 10, 20, 20 }, .first_child = &child };

	@pool() {
		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(&root, &quads);
		test::eq(quads.len(), 1);
		test::eq(quads[0].clip[0], 10);
		test::eq(quads[0].clip[2], 20);
	};
}

fn void a_bordered_clip_cuts_children_inside_its_border() {
	Element child = { .style = { .bg = qbui::rgb(0xffffff) }, .rect = { 0, 0, 50, 50 } };
	Element root = {
		.style = { .clip = true, .rounded = 6, .border = 2, .border_top = 4, .border_color = qbui::rgb(0x808080) },
		.rect = { 10, 10, 20, 20 },
		.first_child = &child
	};

	@pool() {
		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(&root, &quads);
		test::eq(quads.len(), 2); // the border, then the child
		test::eq(quads[1].clip[0], 12);
		test::eq(quads[1].clip[1], 14);
		test::eq(quads[1].clip[2], 16);
		test::eq(quads[1].clip[3], 14);
		test::eq(quads[1].clip_radius[0], 2); // the corner less the widest side
	};
}

fn void a_higher_z_draws_over_later_siblings_and_takes_the_press() {
	Element top = { .style = { .bg = qbui::rgb(0x0000ff), .z = 1 }, .rect = { 0, 0, 20, 20 } };
	Element under = { .style = { .bg = qbui::rgb(0xff0000) }, .rect = { 0, 0, 20, 20 } };
	Element low = { .style = { .bg = qbui::rgb(0x00ff00), .z = -1 }, .rect = { 0, 0, 20, 20 } };
	top.next = &under;
	under.next = &low;
	Element root = { .rect = { 0, 0, 20, 20 }, .first_child = &top };
	top.parent = under.parent = low.parent = &root;

	@pool() {
		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(&root, &quads);
		test::eq(quads.len(), 3);
		test::eq(quads[0].background[1], 1f); // green, z -1, first
		test::eq(quads[1].background[0], 1f); // red, z 0
		test::eq(quads[2].background[2], 1f); // blue, z 1, last
	};
	test::@check(qbui::hit_test(&root, 5, 5) == &top);
}

fn void a_turned_element_shows_and_takes_presses_where_it_turned_to() {
	// a bar 40 wide and 10 high centered at 30, 30, turned a quarter: it stands 10 wide and 40 high
	Element child = { .style = { .bg = qbui::rgb(0xff0000) }, .rect = { 20, 25, 20, 10 } };
	Element bar = {
		.style = { .bg = qbui::rgb(0xffffff), .rotate = 90 },
		.rect = { 10, 25, 40, 10 },
		.first_child = &child
	};
	child.parent = &bar;
	Element root = { .rect = { 0, 0, 60, 60 }, .first_child = &bar };
	bar.parent = &root;

	test::@check(qbui::hit_test(&root, 30, 12) == &bar, "above the center: in the bar as it stands");
	test::@check(qbui::hit_test(&root, 14, 30) == &root, "left of the center: where it lay before");
	test::@check(qbui::hit_test(&root, 30, 25) == &child, "its child turned with it");

	@pool() {
		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(&root, &quads);
		test::eq(quads.len(), 2);
		// a quarter turn: m = 0, n = 1, around the center
		test::eq_approx(quads[0].transform[0], 0f, delta: 1e-5);
		test::eq_approx(quads[0].transform[1], 1f, delta: 1e-5);
		test::eq(quads[1].transform, quads[0].transform); // the child's, the same
	};
}

fn void invisible_elements_draw_nothing() {
	Element root = { .rect = { 0, 0, 10, 10 } };
	@pool() {
		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(&root, &quads);
		test::eq(quads.len(), 0);
	};
}

fn void a_border_lies_inside_across_or_outside_the_box_and_takes_room_for_what_is_inside() {
	Style inside = { .border = 4 };
	Style center = { .border = 4, .border_at = CENTER };
	Style outside = { .border = 4, .border_at = OUTSIDE, .p = 3 };
	test::eq(inside.layout().padding.left, 4f);
	test::eq(center.layout().padding.left, 2f);
	test::eq(outside.layout().padding.left, 3f); // the padding alone: the border moves nothing

	Element e = {
		.style = { .bg = qbui::rgb(0x0000ff), .border = 4, .border_color = qbui::rgb(0xff0000) },
		.rect = { 10, 10, 40, 20 }
	};
	@pool() {
		List{Quad} quads;
		quads.tinit();
		e.style.border_at = OUTSIDE;
		qbui::draw_list(&e, &quads);
		test::eq(quads.len(), 2);
		test::eq(quads[0].bounds, (float[4]) { 10, 10, 40, 20 }); // the background within the box, without a border
		test::eq(quads[0].params[1], 0f);
		test::eq(quads[1].bounds, (float[4]) { 6, 6, 48, 28 }); // the ring around it
		test::eq(quads[1].params[1], 4f);
		test::eq(quads[1].background[3], 0f);

		quads.clear();
		e.style.border_at = CENTER;
		qbui::draw_list(&e, &quads);
		test::eq(quads[1].bounds, (float[4]) { 8, 8, 44, 24 });
	};
}

fn void the_overlay_outlines_every_element_and_skips_hidden_ones() {
	App app;
	defer app.free();
	app.init(mem);
	entity::create{Outlined}(&app, { });
	app.frame();

	@pool() {
		qbui::layout(app.root_tree(), 200, 100);
		List{Quad} quads;
		quads.tinit();
		qbui::draw_outlines(app.root_tree(), &quads);

		// the root, the region and its first row; the second row is scrolled out of the 40 px region
		test::eq(quads.len(), 3);
		test::eq(quads[0].params[1], 1);
		test::eq(quads[2].clip[3], 40);
	};
}

fn void the_overlay_key_toggles_the_overlay_and_reaches_no_entity() {
	App app;
	defer app.free();
	app.init(mem);

	Modifiers mods = { .cmd = true, .alt = true };
	test::@check(app.overlay_key({ .kind = KEY_DOWN, .key = (Key)'i', .mods = mods }));
	test::@check(app.overlay);
	test::@check(app.overlay_key({ .kind = KEY_UP, .key = (Key)'i', .mods = mods }));
	test::@check(app.overlay);

	test::@check(!app.overlay_key({ .kind = KEY_DOWN, .key = (Key)'i' })); // a plain i is typing
	test::@check(!app.overlay_key({ .kind = KEY_DOWN, .key = (Key)'i', .mods = { .cmd = true } }));
	test::@check(!app.overlay_key({ .kind = KEY_DOWN, .key = (Key)'a', .mods = mods }));
	test::@check(app.overlay);
}

struct Outlined {
	Scroll scroll;
}

fn void Outlined.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN }) {
		cx.@div({ .flex = COLUMN, .h = 40, .scroll = &self.scroll }) {
			cx.@div({ .h = 40 }) {
			};
			cx.@div({ .h = 40 }) {
			};
		};
	};
}

fn void a_gradient_fades_with_its_element() {
	GradientStop[2] stops = { { qbui::rgb(0xffffff), 0 }, { qbui::rgb(0x000000), 1 } };
	Element e = { .style = { .bg_gradient = qbui::linear_gradient(0, stops[..]), .fade = 0.5 } };
	e.rect = { 0, 0, 10, 10 };
	@pool() {
		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(&e, &quads);
		test::eq(quads.len(), 1);
		test::eq(quads[0].stop_alpha[0], 0.5f);
		test::eq(quads[0].stop_alpha[1], 0.5f);
	};
}
