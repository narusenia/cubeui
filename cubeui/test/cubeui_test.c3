module cubeui_test @test;
import cubeui;

fn void add_works()
{
	test::eq(cubeui::add(2, 3), 5);
}
