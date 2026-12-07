module components::render_test @test;
import components, qbui, qbui::kit;

// Every component of the gallery renders, in the light theme and in the dark one.
fn void the_gallery_renders_in_both_themes() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
	entity::create{Gallery}(&app, components::new_gallery(&app));
	foreach (Theme theme : { qbui::LIGHT, qbui::DARK }) {
		app.set_theme(theme);
		@pool() {
			test::eq(app.render_offscreen(760, 1500, 1, tmem)!!.len, 760 * 1500 * 4);
		};
	}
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
		test::eq(app.render_offscreen(760, 760, 1, tmem)!!.len, 760 * 760 * 4);
	};
}

// The "Show line numbers" checkbox takes a typed lambda as its handler, which runs as a method would.
fn void a_typed_lambda_is_a_handler() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
	entity::Handle{Gallery} h = entity::create{Gallery}(&app, components::new_gallery(&app));
	app.set_root(h);
	app.step(760, 1500);
	bool before = h.get(&app)!!.checked;
	app.click_element(qbui::find_text(app.root_tree(), "Show line numbers"));
	test::eq(h.get(&app)!!.checked, !before);
}
