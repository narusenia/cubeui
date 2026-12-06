module qbui::image_test @test;
import qbui, qbui::entity, std::collections::list;

// 4 x 2: red, green, blue, transparent; then four half-transparent whites
const String PIXELS = "test/assets/pixels.png";

fn void a_png_is_decoded_into_the_image_atlas() {
	App app;
	app.init(mem);
	defer app.free();

	Image first = app.load_image(PIXELS)!!;
	Image second = app.load_image(PIXELS)!!;

	test::eq(first.width, (uint)4);
	test::eq(first.height, (uint)2);
	test::eq(second.x, (uint)4 + qbui::IMAGE_GAP); // packed next to the first
	test::@check(app.images.dirty);
	char[] p = app.images.pixels;
	sz row = (sz)app.images.width * 4;
	test::eq(p[0:4], (char[]) { 255, 0, 0, 255 });
	test::eq(p[8:4], (char[]) { 0, 0, 255, 255 });
	test::eq(p[row:4], (char[]) { 128, 128, 128, 128 }); // premultiplied
}

fn void files_that_are_not_png_are_unreadable() {
	App app;
	app.init(mem);
	defer app.free();

	test::eq(@catch(app.load_image("test/image_test.c3")), qbui::IMAGE_UNREADABLE);
	test::eq(@catch(app.load_image("test/assets/missing.png")), qbui::IMAGE_UNREADABLE);
}

struct Gallery {
	Image image;
}

fn void Gallery.render(&self, Cx* cx) {
	cx.@div({ .align = START }) {
		cx.image(self.image);
		cx.image(self.image, { .w = 40, .rounded = 4 });
	};
}

fn void images_take_their_size_and_keep_the_aspect_ratio() {
	App app;
	app.init(mem);
	defer app.free();
	entity::create{Gallery}(&app, { app.load_image(PIXELS)!! });
	app.frame();

	@pool() {
		qbui::layout(app.root_tree(), 200, 100, tmem);
		Element* natural = app.root_tree().first_child;
		Element* wide = natural.next;
		test::eq(natural.rect.w, 4);
		test::eq(natural.rect.h, 2);
		test::eq(wide.rect.w, 40);
		test::eq(wide.rect.h, 20);

		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(app.root_tree(), &quads);
		test::eq(quads.len(), 2);
		test::eq(quads[1].params[3], 2); // an image quad
		test::eq(quads[1].params[0], 4);
		test::eq(quads[1].uv[2], 4); // atlas pixels
	};
}

fn void an_image_at_2x_takes_half_its_pixels_in_logical_pixels() {
	App app;
	app.init(mem);
	defer app.free();
	entity::create{Gallery}(&app, { app.load_image(PIXELS, scale: 2)!! });
	app.frame();

	@pool() {
		qbui::layout(app.root_tree(), 200, 100, tmem);
		Element* natural = app.root_tree().first_child;
		test::eq(natural.rect.w, 2);
		test::eq(natural.rect.h, 1);
		test::eq(natural.next.rect.h, 20); // a set width keeps the aspect ratio
	};
}
