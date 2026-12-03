module flex_test @test;
import flex;

fn void add_works()
{
	test::eq(flex::add(2, 3), 5);
}
