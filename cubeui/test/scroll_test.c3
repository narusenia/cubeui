module cubeui::scroll_test @test;
import cubeui, cubeui::entity, std::collections::list;

struct Feed {
	Scroll scroll;
}

// A 100 px high region over ten 30 px rows: 300 px of content, so it scrolls up to 200 px.
// The root always fills the window, so the region sits inside it.
fn void Feed.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN }) {
		cx.@div({ .flex = COLUMN, .h = 100, .scroll = &self.scroll }) {
			for (int i = 0; i < 10; i++) {
				cx.@div({ .h = 30, .bg = cubeui::rgb(0x336699) }) {
				};
			}
		};
	};
}

macro Feed* @open(App* app, float scroll_y) {
	app.init(mem);
	entity::Handle{Feed} h = entity::create(&app.entities, { .scroll = { .y = scroll_y } });
	app.frame();
	return h.get(&app.entities)!!;
}

fn void layout_moves_the_content_by_the_scroll_position() {
	App app;
	defer app.free();
	Feed* feed = @open(&app, 50);

	@pool() {
		cubeui::layout(app.root_tree(), 200, 400, tmem);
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
		cubeui::layout(app.root_tree(), 200, 400, tmem);

		test::eq(feed.scroll.y, 200);
	};
}

fn void wheel_events_scroll_the_region_under_the_pointer() {
	App app;
	defer app.free();
	Feed* feed = @open(&app, 0);

	@pool() {
		cubeui::layout(app.root_tree(), 200, 400, tmem);
	};

	test::@check(app.scroll({ .kind = SCROLL, .x = 10, .y = 10, .dy = 40 }));
	test::eq(feed.scroll.y, 40);
	test::@check(app.needs_frame()); // the feed renders again, so it can show the new position
	app.frame();
	@pool() {
		cubeui::layout(app.root_tree(), 200, 400, tmem);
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
		cubeui::layout(app.root_tree(), 200, 400, tmem);
		List{Quad} quads;
		quads.tinit();
		cubeui::draw_list(app.root_tree(), &quads);

		// rows at -15, 15, 45, 75 overlap 0..100; the row at 105 and later are dropped
		test::eq(quads.len(), 4);
		test::eq(quads[0].bounds[1], -15);
		foreach (q : quads) {
			test::eq(q.clip[1], 0);
			test::eq(q.clip[2], 200);
			test::eq(q.clip[3], 100);
		}
	};
}
