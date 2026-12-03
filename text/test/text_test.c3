module text_test @test;
import text;

fn void add_works()
{
	test::eq(text::add(2, 3), 5);
}
