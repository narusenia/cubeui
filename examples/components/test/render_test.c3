module components::render_test @test;
import components, qbui;

// Every component of the gallery renders, in the light theme and in the dark one.
fn void the_gallery_renders_in_both_themes() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../assets/fonts/NotoSansJP.ttf")!!;
	entity::create{Gallery}(&app, components::new_gallery(&app));
	foreach (Theme theme : { qbui::LIGHT, qbui::DARK }) {
		app.set_theme(theme);
		@pool() {
			test::eq(app.render_offscreen(760, 1500, 1, tmem)!!.len, 760 * 1500 * 4);
		};
	}
}
