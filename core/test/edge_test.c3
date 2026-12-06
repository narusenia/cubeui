module cubeui::edge_test @test;
import cubeui;

fn void the_edges_of_a_frameless_window_resize_it_and_the_middle_does_not() {
	float[<2>] size = { 400, 300 };
	test::eq(cubeui::edge_area(size, 2, 2), WindowArea.RESIZE_TOP_LEFT);
	test::eq(cubeui::edge_area(size, 200, 1), WindowArea.RESIZE_TOP);
	test::eq(cubeui::edge_area(size, 399, 0), WindowArea.RESIZE_TOP_RIGHT);
	test::eq(cubeui::edge_area(size, 397, 150), WindowArea.RESIZE_RIGHT);
	test::eq(cubeui::edge_area(size, 399, 299), WindowArea.RESIZE_BOTTOM_RIGHT);
	test::eq(cubeui::edge_area(size, 200, 296), WindowArea.RESIZE_BOTTOM);
	test::eq(cubeui::edge_area(size, 0, 299), WindowArea.RESIZE_BOTTOM_LEFT);
	test::eq(cubeui::edge_area(size, 3, 150), WindowArea.RESIZE_LEFT);
	test::eq(cubeui::edge_area(size, 200, 150), WindowArea.NORMAL);
	test::eq(cubeui::edge_area(size, 6, 6), WindowArea.NORMAL);
}
