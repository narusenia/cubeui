module components::render_test @test;
import components, qbui, qbui::kit;

// Every page of the gallery renders, in the light theme and in the dark one.
fn void every_page_renders_in_both_themes() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
	entity::Handle{Gallery} h = entity::create{Gallery}(&app, components::new_gallery(&app));
	foreach (Theme theme : { qbui::LIGHT, qbui::DARK }) {
		app.set_theme(theme);
		foreach (page : Page::values) {
			h.get(&app)!!.page = page;
			h.notify(&app);
			@pool() {
				test::eq(app.render_offscreen(980, 720, 1, tmem)!!.len, 980 * 720 * 4);
			};
		}
	}
}

// The sidebar opens the page chosen in it.
fn void the_sidebar_opens_a_page() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
	entity::Handle{Gallery} h = entity::create{Gallery}(&app, components::new_gallery(&app));
	app.set_root(h);
	app.step(980, 720);
	app.click_element(qbui::find_text(app.root_tree(), "Numbers"));
	test::eq(h.get(&app)!!.page, Page.NUMBERS);
	test::@check(qbui::find_text(app.root_tree(), "80%") != null, "the scrubbers show");
}

// Toasts of each kind, the custom one among them, draw over the gallery.
fn void the_gallery_draws_its_toasts() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
	entity::Handle{Gallery} h = entity::create{Gallery}(&app, components::new_gallery(&app));
	Cx cx = { .app = &app, .entity = h.index };
	Gallery* g = h.get(&app)!!;
	foreach (kind : kit::ToastKind::values) {
		g.toaster.show(&cx, { .title = "A toast", .description = "with a description", .kind = kind });
	}
	g.toaster.show(&cx, { .title = "Uploading", .custom = 1 });
	@pool() {
		test::eq(app.render_offscreen(980, 720, 1, tmem)!!.len, 980 * 720 * 4);
	};
}

// The "Show line numbers" checkbox takes a typed lambda as its handler, which runs as a method would.
fn void a_typed_lambda_is_a_handler() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
	entity::Handle{Gallery} h = entity::create{Gallery}(&app, components::new_gallery(&app));
	h.get(&app)!!.page = CHOICES;
	app.set_root(h);
	app.step(980, 720);
	bool before = h.get(&app)!!.checked;
	app.click_element(qbui::find_text(app.root_tree(), "Show line numbers"));
	test::eq(h.get(&app)!!.checked, !before);
}
