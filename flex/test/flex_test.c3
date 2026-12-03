module flex_test @test;
import flex;

macro void @expect(Rect r, float x, float y, float w, float h)
{
	test::eq(r.x, x);
	test::eq(r.y, y);
	test::eq(r.w, w);
	test::eq(r.h, h);
}

fn void row_with_gap_and_padding()
{
	Node[3] n = {
		{ .style = { .gap = 10, .padding = { 5, 5, 5, 5 }, .align = START }, .children = { 1, 2 } },
		{ .style = { .width = 20, .height = 10 } },
		{ .style = { .width = 30, .height = 15 } },
	};
	Rect[3] out;
	flex::compute(&n, 0, 200, 100, &out);
	@expect(out[1], 5, 5, 20, 10);
	@expect(out[2], 35, 5, 30, 15);
}

fn void grow_shares_free_space()
{
	Node[3] n = {
		{ .children = { 1, 2 } },
		{ .style = { .grow = 1 } },
		{ .style = { .grow = 3 } },
	};
	Rect[3] out;
	flex::compute(&n, 0, 100, 50, &out);
	@expect(out[1], 0, 0, 25, 50); // stretched on the cross axis
	@expect(out[2], 25, 0, 75, 50);
}

fn void justify_center_end_and_space_between()
{
	Node[3] n = {
		{ .style = { .justify = CENTER, .align = START }, .children = { 1, 2 } },
		{ .style = { .width = 10, .height = 10 } },
		{ .style = { .width = 10, .height = 10 } },
	};
	Rect[3] out;
	flex::compute(&n, 0, 100, 10, &out);
	test::eq(out[1].x, 40);
	n[0].style.justify = END;
	flex::compute(&n, 0, 100, 10, &out);
	test::eq(out[1].x, 80);
	n[0].style.justify = SPACE_BETWEEN;
	flex::compute(&n, 0, 100, 10, &out);
	test::eq(out[1].x, 0);
	test::eq(out[2].x, 90);
}

fn void column_align_center()
{
	Node[3] n = {
		{ .style = { .direction = COLUMN, .align = CENTER, .gap = 4 }, .children = { 1, 2 } },
		{ .style = { .width = 20, .height = 10 } },
		{ .style = { .width = 40, .height = 10 } },
	};
	Rect[3] out;
	flex::compute(&n, 0, 100, 100, &out);
	@expect(out[1], 40, 0, 20, 10);
	@expect(out[2], 30, 14, 40, 10);
}

fn void nested_size_comes_from_content()
{
	Node[4] n = {
		{ .style = { .align = START }, .children = { 1 } },
		{ .style = { .direction = COLUMN, .padding = { 2, 3, 2, 3 }, .align = START }, .children = { 2, 3 } },
		{ .style = { .width = 10, .height = 5 } },
		{ .style = { .width = 6, .height = 5 } },
	};
	Rect[4] out;
	flex::compute(&n, 0, 100, 100, &out);
	@expect(out[1], 0, 0, 16, 14);
	@expect(out[2], 3, 2, 10, 5);
	@expect(out[3], 3, 7, 6, 5);
}
