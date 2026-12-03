module cubeui::draw_test @test;
import cubeui, std::collections::list;

fn void shadows_come_before_their_element()
{
	Element child = { .style = { .bg = cubeui::rgb(0xffffff), .rounded = 6, .shadow = { .y = 4, .blur = 8, .color = { 0, 0, 0, 255 } } },
		.rect = { 10, 20, 30, 40 } };
	Element root = { .style = { .bg = cubeui::rgb(0x000000), .border = 2, .border_color = cubeui::rgb(0xff0000) },
		.rect = { 0, 0, 100, 100 }, .first_child = &child };
	@pool()
	{
		List{Quad} quads;
		quads.tinit();
		cubeui::draw_list(&root, &quads);
		test::eq(quads.len(), 3);
		test::eq(quads[0].params[1], 2);              // root border width
		test::eq(quads[0].border_color[0], 1);        // red
		test::eq(quads[1].bounds[1], 24);             // shadow moved down by 4
		test::eq(quads[1].params[2], 8);              // shadow blur
		test::eq(quads[2].bounds[0], 10);
		test::eq(quads[2].params[0], 6);              // corner radius
	};
}

fn void invisible_elements_draw_nothing()
{
	Element root = { .rect = { 0, 0, 10, 10 } };
	@pool()
	{
		List{Quad} quads;
		quads.tinit();
		cubeui::draw_list(&root, &quads);
		test::eq(quads.len(), 0);
	};
}
