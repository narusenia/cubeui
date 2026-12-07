module qbui::scroll_test @test;
import qbui, qbui::entity, text, std::time, std::collections::list;

struct Feed {
	Scroll scroll;
}

// A 100 px high region over ten 30 px rows: 300 px of content, so it scrolls up to 200 px.
// The root always fills the window, so the region sits inside it.
fn void Feed.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN }) {
		cx.@div({ .flex = COLUMN, .h = 100, .scroll = &self.scroll }) {
			for (int i = 0; i < 10; i++) {
				cx.@div({ .h = 30, .bg = qbui::rgb(0x336699) }) {
				};
			}
		};
	};
}

macro Feed* @open(App* app, float scroll_y) {
	app.init(mem);
	entity::Handle{Feed} h = entity::create(app, { .scroll = { .y = scroll_y } });
	app.frame();
	return h.get(app)!!;
}

fn void layout_moves_the_content_by_the_scroll_position() {
	App app;
	defer app.free();
	Feed* feed = @open(&app, 50);

	@pool() {
		qbui::layout(app.root_tree(), 200, 400, tmem);
		Element* region = app.root_tree().first_child;

		test::eq(feed.scroll.max_y, 200);
		test::eq(region.rect.y, 0);
		test::eq(region.first_child.rect.y, -50);
		test::eq(region.first_child.next.rect.y, -20);
	};
}

fn void layout_clamps_the_position_to_the_content() {
	App app;
	defer app.free();
	Feed* feed = @open(&app, 1000);

	@pool() {
		qbui::layout(app.root_tree(), 200, 400, tmem);

		test::eq(feed.scroll.y, 200);
	};
}

fn void wheel_events_scroll_the_region_under_the_pointer() {
	App app;
	defer app.free();
	Feed* feed = @open(&app, 0);

	@pool() {
		qbui::layout(app.root_tree(), 200, 400, tmem);
	};

	test::@check(app.scroll({ .kind = SCROLL, .x = 10, .y = 10, .dy = 40 }));
	test::eq(feed.scroll.y, 40);
	test::@check(app.needs_frame()); // the feed renders again, so it can show the new position
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 200, 400, tmem);
	};

	test::@check(app.scroll({ .kind = SCROLL, .x = 10, .y = 10, .dy = 500 }));
	test::eq(feed.scroll.y, 200);

	// already at the end, and below the region
	test::@check(!app.scroll({ .kind = SCROLL, .x = 10, .y = 10, .dy = 10 }));
	test::@check(!app.scroll({ .kind = SCROLL, .x = 10, .y = 150, .dy = -10 }));
	test::eq(feed.scroll.y, 200);
}

fn void rows_are_cut_to_the_region_and_hidden_rows_are_dropped() {
	App app;
	defer app.free();
	@open(&app, 15);

	@pool() {
		qbui::layout(app.root_tree(), 200, 400, tmem);
		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(app.root_tree(), &quads);

		// rows at -15, 15, 45, 75 overlap 0..100; the row at 105 and later are dropped; the scroll bar comes last
		test::eq(quads.len(), 5);
		test::eq(quads[0].bounds[1], -15);
		foreach (q : quads) {
			test::eq(q.clip[1], 0);
			test::eq(q.clip[2], 200);
			test::eq(q.clip[3], 100);
		}
	};
}

fn void the_scroll_bar_shows_the_visible_part_and_the_position() {
	foreach (i, scroll_y : (float[]) { 0, 100, 200 }) {
		App app;
		defer app.free();
		@open(&app, scroll_y);

		@pool() {
			qbui::layout(app.root_tree(), 200, 400, tmem);
			List{Quad} quads;
			quads.tinit();
			qbui::draw_list(app.root_tree(), &quads);

			// a 96 px track (100 less 2 px gaps); 100 of 300 px are visible, so the thumb is a third of it
			Quad thumb = quads[^1];
			test::eq(thumb.bounds[0], 192);
			test::eq(thumb.bounds[3], 32);
			test::eq(thumb.bounds[1], 2 + 32 * i);
		};
	}
}

fn void a_region_whose_content_fits_has_no_scroll_bar() {
	App app;
	defer app.free();
	@open(&app, 0);

	@pool() {
		qbui::layout(app.root_tree(), 200, 400, tmem);
		app.root_tree().first_child.style.scroll.max_y = 0; // as if the rows fit
		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(app.root_tree(), &quads);

		test::eq(quads.len(), 4);
	};
}

fn void dragging_the_thumb_scrolls_the_region() {
	App app;
	defer app.free();
	Feed* feed = @open(&app, 0);

	@pool() {
		qbui::layout(app.root_tree(), 200, 400, tmem);
	};

	// the thumb is 192..198 x 2..34; it travels 64 px for 200 px of content
	test::@check(app.pointer({ .kind = POINTER_DOWN, .button = qbui::LEFT_BUTTON, .x = 195, .y = 10 }));
	test::@check(app.pointer({ .kind = POINTER_MOVE, .x = 150, .y = 42 })); // off the thumb sideways still drags
	test::eq(feed.scroll.y, 100);
	test::@check(app.needs_frame());
	test::@check(app.pointer({ .kind = POINTER_UP, .button = qbui::LEFT_BUTTON, .x = 150, .y = 500 }));
	test::eq(feed.scroll.y, 200);

	app.pointer({ .kind = POINTER_MOVE, .x = 150, .y = 10 }); // released: moving no longer scrolls
	test::eq(feed.scroll.y, 200);
}

fn void a_press_beside_the_thumb_does_not_drag() {
	App app;
	defer app.free();
	Feed* feed = @open(&app, 0);

	@pool() {
		qbui::layout(app.root_tree(), 200, 400, tmem);
	};

	app.pointer({ .kind = POINTER_DOWN, .button = qbui::LEFT_BUTTON, .x = 100, .y = 10 });
	app.pointer({ .kind = POINTER_MOVE, .x = 100, .y = 60 });
	test::eq(feed.scroll.y, 0);
}

fn void a_press_on_the_track_scrolls_a_page_toward_it() {
	App app;
	defer app.free();
	Feed* feed = @open(&app, 0);

	@pool() {
		qbui::layout(app.root_tree(), 200, 400, tmem);
	};

	// a page of the 100 px region is 60 px; the thumb starts at the top, so presses below it page down
	app.pointer({ .kind = POINTER_DOWN, .button = qbui::LEFT_BUTTON, .x = 195, .y = 90 });
	app.pointer({ .kind = POINTER_UP, .button = qbui::LEFT_BUTTON, .x = 195, .y = 90 });
	test::eq(feed.scroll.y, 60);
	app.pointer({ .kind = POINTER_MOVE, .x = 195, .y = 60 }); // no drag after the release
	test::eq(feed.scroll.y, 60);
	@pool() {
		qbui::layout(app.root_tree(), 200, 400, tmem);
	};
	app.pointer({ .kind = POINTER_DOWN, .button = qbui::LEFT_BUTTON, .x = 195, .y = 4 });
	test::eq(feed.scroll.y, 0);
}

fn void a_press_held_on_the_track_pages_until_the_thumb_reaches_it() {
	App app;
	defer app.free();
	Feed* feed = @open(&app, 0);
	@pool() {
		qbui::layout(app.root_tree(), 200, 400, tmem);
	};

	app.set_time((Duration)0);
	app.frame();
	app.pointer({ .kind = POINTER_DOWN, .button = qbui::LEFT_BUTTON, .x = 195, .y = 90 });
	test::eq(feed.scroll.y, 60);
	test::@check(app.needs_frame());
	app.frame();
	test::@check(!app.needs_frame(), "nothing to do until it pages again");
	test::eq(app.wait_ms(), 400);
	for (int i = 0; i <= 4; i++) {
		@pool() {
			qbui::layout(app.root_tree(), 200, 400, tmem);
		};
		app.set_time(qbui::TRACK_REPEAT_DELAY + qbui::TRACK_REPEAT_EVERY * i);
		app.frame();
		if (i == 0) test::eq(feed.scroll.y, 120);
	}
	test::eq(feed.scroll.y, 180); // the thumb, 60..92, is under the pointer now
	app.pointer({ .kind = POINTER_UP, .button = qbui::LEFT_BUTTON, .x = 195, .y = 90 });
	test::@check(!app.window.track_hold.held);
}

fn void the_thumb_under_the_pointer_is_marked_to_draw_darker() {
	App app;
	defer app.free();
	Feed* feed = @open(&app, 0);
	@pool() {
		qbui::layout(app.root_tree(), 200, 400, tmem);
	};

	test::@check(app.pointer({ .kind = POINTER_MOVE, .x = 195, .y = 10 }));
	test::eq(feed.scroll.hover, 1);
	app.pointer({ .kind = POINTER_MOVE, .x = 100, .y = 10 });
	test::eq(feed.scroll.hover, 0);
}

fn void keys_no_entity_takes_scroll_the_region() {
	App app;
	defer app.free();
	Feed* feed = @open(&app, 0);

	@pool() {
		qbui::layout(app.root_tree(), 200, 400, tmem);
	};

	test::@check(app.key({ .kind = KEY_DOWN, .key = DOWN }));
	test::eq(feed.scroll.y, qbui::SCROLL_LINE);
	app.key({ .kind = KEY_DOWN, .key = END });
	test::eq(feed.scroll.y, 200);
	app.key({ .kind = KEY_DOWN, .key = SPACE, .mods = { .shift = true } });
	test::eq(feed.scroll.y, 140);
	app.key({ .kind = KEY_DOWN, .key = HOME });
	test::eq(feed.scroll.y, 0);
	test::@check(!app.key({ .kind = KEY_DOWN, .key = DOWN, .mods = { .cmd = true } }));
	test::eq(feed.scroll.y, 0);
}

struct Strip {
	Scroll outer;
	Scroll strip;
}

// A 100 px high region; its first row is a strip that only scrolls sideways.
fn void Strip.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN }) {
		cx.@div({ .flex = COLUMN, .h = 100, .scroll = &self.outer }) {
			cx.@div({ .h = 30, .scroll = &self.strip }) {
				cx.@div({ .w = 400, .h = 30 }) {
				};
			};
			for (int i = 0; i < 5; i++) {
				cx.@div({ .h = 30 }) {
				};
			}
		};
	};
}

fn void a_key_scrolls_the_region_around_one_that_cannot_move_that_way() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Strip} h = entity::create(&app, (Strip) { });
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 200, 400, tmem);
	};
	app.pointer({ .kind = POINTER_MOVE, .x = 50, .y = 10 }); // over the strip

	test::@check(app.key({ .kind = KEY_DOWN, .key = DOWN }));
	test::eq(h.get(&app)!!.outer.y, qbui::SCROLL_LINE);
	test::eq(h.get(&app)!!.strip.y, 0);
}

struct Styled {
	Scroll scroll;
}

fn void Styled.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN }) {
		cx.@div(
			{
				.flex = COLUMN,
				.h = 100,
				.scroll = &self.scroll,
				.scroll_bar = { .width = 10, .color = qbui::rgb(0xff0000) }
			}
		) {
			cx.@div({ .h = 300 }) {
			};
		};
	};
}

fn void the_scroll_bar_takes_its_width_and_color_from_the_style() {
	App app;
	defer app.free();
	app.init(mem);
	entity::create{Styled}(&app, { });
	app.frame();

	@pool() {
		qbui::layout(app.root_tree(), 200, 400, tmem);
		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(app.root_tree(), &quads);

		Quad thumb = quads[^1];
		test::eq(thumb.bounds[0], 188);
		test::eq(thumb.bounds[2], 10);
		test::eq(thumb.background[0], 1);
		test::eq(thumb.params[0], 5);
	};
}

struct Nested {
	Scroll outer;
	Scroll inner;
}

// A rounded 100 px region with a 40 px spacer and then a square region that reaches its bottom.
fn void Nested.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN }) {
		cx.@div({ .flex = COLUMN, .h = 100, .rounded = 12, .scroll = &self.outer }) {
			cx.@div({ .h = 40 }) {
			};
			cx.@div({ .flex = COLUMN, .h = 60, .scroll = &self.inner }) {
				cx.@div({ .h = 60, .bg = qbui::rgb(0x336699) }) {
				};
			};
		};
	};
}

fn void children_take_the_rounded_corners_their_clip_shares_with_the_region() {
	App app;
	defer app.free();
	app.init(mem);
	entity::create{Nested}(&app, { });
	app.frame();

	@pool() {
		qbui::layout(app.root_tree(), 200, 400, tmem);
		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(app.root_tree(), &quads);

		test::eq(quads.len(), 1);
		test::eq(quads[0].clip[1], 40);
		float[4] radius = { 0, 0, 12, 12 }; // only the bottom corners are the rounded region's
		test::eq(quads[0].clip_radius, radius);
	};
}

fn void revealing_a_box_scrolls_by_the_least_needed() {
	App app;
	defer app.free();
	Feed* feed = @open(&app, 0);
	@pool() {
		qbui::layout(app.root_tree(), 200, 400, tmem);
	};
	test::eq(feed.scroll.view_h, 100f);

	feed.scroll.reveal(0, 50, 1, 20); // already in view
	test::eq(feed.scroll.y, 0f);
	feed.scroll.reveal(0, 150, 1, 20); // below: its bottom edge meets the region's
	test::eq(feed.scroll.y, 70f);
	feed.scroll.reveal(0, 40, 1, 20); // above: its top edge meets the region's
	test::eq(feed.scroll.y, 40f);
	feed.scroll.reveal(0, 0, 1, 300); // taller than the region: its top shows
	test::eq(feed.scroll.y, 0f);
}

struct LongList {
	Scroll scroll;
}

fn void LongList.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN }) {
		cx.@uniform_list(&self.scroll, 100_000, 20, { .h = 100 } ; sz row) {
			cx.box({ .key = (ulong)row });
		};
	};
}

fn void a_uniform_list_renders_only_the_rows_in_view() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{LongList} h = entity::create(&app, { .scroll = { .y = 50_010 } });
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 200, 400, tmem);
	};
	(void)h.notify(&app);
	app.frame();

	@pool() {
		qbui::layout(app.root_tree(), 200, 400, tmem);
		Element* list = app.root_tree().first_child;
		LongList* l = h.get(&app)!!;
		test::eq(l.scroll.max_y, 100_000 * 20f - 100);
		test::eq(l.scroll.y, 50_010f);
		// a spacer, rows 2500 to 2505 (the first and last cut), and a spacer
		sz children = 0;
		for (Element* c = list.first_child; c; c = c.next) children++;
		test::eq(children, 8);
		Element* first = list.first_child.next;
		test::eq(first.first_child.style.key, (ulong)2500);
		test::eq(first.rect.y, -10f);
	};
}

fn void row_heights_find_tops_and_rows() {
	RowHeights rows;
	rows.init(mem);
	defer rows.free();
	rows.reset(1000, 10);

	test::eq(rows.top(1000), 10_000f);
	rows.set(3, 40); // rows 0..2 at 0, 10, 20; row 3 at 30..70; row 4 at 70
	test::eq(rows.top(4), 70f);
	test::eq(rows.top(1000), 10_030f);
	test::eq(rows.row_at(0), (sz)0);
	test::eq(rows.row_at(29.5f), (sz)2);
	test::eq(rows.row_at(30), (sz)3);
	test::eq(rows.row_at(69), (sz)3);
	test::eq(rows.row_at(70), (sz)4);
	test::eq(rows.row_at(1e9f), (sz)999);
}

fn void layout_marks_a_region_whose_size_changed() {
	App app;
	defer app.free();
	Feed* feed = @open(&app, 0);

	@pool() {
		qbui::layout(app.root_tree(), 200, 400, tmem);
		test::eq(feed.scroll.resized, true); // the first layout gives it a size
		feed.scroll.resized = false; // as the App does when it renders the entity again
		qbui::layout(app.root_tree(), 200, 400, tmem);
		test::eq(feed.scroll.resized, false);
		qbui::layout(app.root_tree(), 300, 400, tmem);
		test::eq(feed.scroll.resized, true);
	};
}

struct TextList {
	Scroll scroll;
	int changed; // the row whose text has a mark, or -1
}

fn void TextList.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN }) {
		cx.@uniform_list(&self.scroll, 100_000, 20, { .h = 200 } ; sz row) {
			cx.textf("line %d%s", row, row == self.changed ? " *" : "", style: { .nowrap = true });
		};
	};
}

// Rows already shown keep their shaping: scrolling shapes the rows that come into view, and an edit only its row.
fn void only_new_and_changed_rows_are_shaped() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
	entity::Handle{TextList} h = entity::create(&app, { .changed = -1 });
	text::Font* font = app.fonts.get(0);

	for (int frame = 0; frame < 3; frame++) {
		(void)h.notify(&app);
		app.frame();
		@pool() {
			qbui::layout(app.root_tree(), 300, 400, tmem, &app.fonts);
			List{Quad} quads;
			quads.tinit();
			qbui::draw_list(app.root_tree(), &quads, null, &app.fonts, 1);
		};
	}
	ulong before = font.shapes;
	(void)h.notify(&app);
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 300, 400, tmem, &app.fonts);
	};
	test::eq(font.shapes, before); // nothing changed

	TextList* list = h.get(&app)!!;
	// the first frame, before layout gave the list its height, rendered rows 0 to 99; rows 200 to 209 are new
	list.scroll.y = 4000;
	(void)h.notify(&app);
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 300, 400, tmem, &app.fonts);
	};
	test::eq(font.shapes - before, (ulong)10);

	list.changed = 205;
	(void)h.notify(&app);
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 300, 400, tmem, &app.fonts);
	};
	test::eq(font.shapes - before, (ulong)11); // only the changed row
}

struct ShrinkingList {
	Scroll scroll;
	sz count;
}

fn void ShrinkingList.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN }) {
		cx.@uniform_list(&self.scroll, self.count, 20, { .h = 100 } ; sz row) {
			cx.box({ .key = (ulong)row });
		};
	};
}

fn void a_list_that_shrinks_under_its_scroll_position_shows_its_last_rows() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{ShrinkingList} h = entity::create(&app, { .scroll = { .y = 19_900 }, .count = 1000 });
	for (int i = 0; i < 2; i++) {
		app.frame();
		@pool() {
			qbui::layout(app.root_tree(), 200, 400, tmem);
		};
	}

	h.get(&app)!!.scroll.resized = false; // the App clears it when it draws
	h.get(&app)!!.count = 50;
	(void)h.notify(&app);
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 200, 400, tmem);
	};
	ShrinkingList* l = h.get(&app)!!;
	test::eq(l.scroll.y, 900f);
	test::@check(l.scroll.resized, "the rows were picked for the old position: the list renders again");

	(void)h.notify(&app); // as the App does for a resized region when it draws
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 200, 400, tmem);
	};
	sz rows = 0;
	for (Element* c = app.root_tree().first_child.first_child; c; c = c.next) if (c.style.key >= 45) rows++;
	test::@check(rows == 5, "the last rows show: %s", rows);
}

struct Hiding {
	Scroll scroll;
	ScrollBarMode mode;
}

// Ten 30 px rows in a 100 px region whose thumbs show as `mode` says.
fn void Hiding.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN }) {
		cx.@div({ .flex = COLUMN, .h = 100, .scroll = &self.scroll, .scroll_bar = { .mode = self.mode } }) {
			for (int i = 0; i < 10; i++) {
				cx.@div({ .h = 30, .bg = qbui::rgb(0x336699) }) {
				};
			}
		};
	};
}

// Render at `ms`, lay out at 200 x 400 and run transitions, as a window's draw does; the quads drawn.
macro List{Quad} @draw_at(App* app, int ms) {
	app.set_time(ms * time::MS);
	app.frame();
	Element* root = app.root_tree();
	qbui::layout(root, 200, 400, tmem);
	app.run_transitions(root);
	List{Quad} quads;
	quads.tinit();
	qbui::draw_list(root, &quads);
	return quads;
}

fn void hidden_scroll_bars_draw_nothing_and_have_no_track() {
	App app;
	defer app.free();
	app.init(mem);
	entity::Handle{Hiding} h = entity::create(&app, (Hiding) { .mode = HIDDEN });
	app.window.pointer_x = 1000;

	@pool() {
		test::eq(@draw_at(&app, 0).len(), 4); // the rows in view, and no thumb
		Element* region = app.root_tree().first_child;
		test::eq(qbui::scroll_thumbs(region).vertical.w, 0);
		test::@check(app.scroll({ .kind = SCROLL, .x = 10, .y = 10, .dy = 40 }), "the wheel still scrolls");
		test::eq(h.get(&app)!!.scroll.y, 40);
	};
}

fn void auto_hiding_scroll_bars_show_while_scrolling_and_fade_out_at_rest() {
	App app;
	defer app.free();
	app.init(mem);
	entity::Handle{Hiding} h = entity::create(&app, (Hiding) { .mode = AUTO_HIDE });
	app.window.pointer_x = 1000; // away from the region

	@pool() {
		test::eq(@draw_at(&app, 0).len(), 4); // at rest from the start
		test::@check(!app.needs_frame());

		h.get(&app)!!.scroll.y = 30;
		test::eq(@draw_at(&app, 100).len(), 5);
		test::eq(@draw_at(&app, 900).len(), 5); // resting
		test::@check(app.needs_frame(), "frames go on until the thumb is gone");
		List{Quad} fading = @draw_at(&app, 100 + 800 + 150);
		test::eq(fading.len(), 5);
		test::@check(fading[^1].background[3] < 0.3f, "halfway faded: %s", fading[^1].background[3]);
		test::eq(@draw_at(&app, 1300).len(), 4);
		test::@check(!app.needs_frame(), "gone, so no more frames");
	};
}

fn void auto_hiding_scroll_bars_show_while_the_pointer_is_over_the_region() {
	App app;
	defer app.free();
	app.init(mem);
	entity::create{Hiding}(&app, { .mode = AUTO_HIDE });
	app.window.pointer_x = 1000;

	@pool() {
		test::eq(@draw_at(&app, 0).len(), 4);
		app.pointer({ .kind = POINTER_MOVE, .x = 50, .y = 50 });
		test::eq(@draw_at(&app, 100).len(), 5);
		test::eq(@draw_at(&app, 5000).len(), 5); // still over it
		test::@check(!app.needs_frame(), "a still pointer asks for no frames");

		app.pointer({ .kind = POINTER_MOVE, .x = 50, .y = 300 });
		test::eq(@draw_at(&app, 5100).len(), 5);
		test::eq(@draw_at(&app, 5000 + 1200).len(), 4);
	};
}
