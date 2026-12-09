module flex_test @test;
import flex;

macro void @expect(Rect r, float x, float y, float w, float h) {
	test::eq(r.x, x);
	test::eq(r.y, y);
	test::eq(r.w, w);
	test::eq(r.h, h);
}

fn void row_with_gap_and_padding() {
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

fn void grow_shares_free_space() {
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

fn void children_with_the_same_basis_and_grow_end_the_same_size_whatever_their_content() {
	Node[3] n = {
		{ .style = { .align = START }, .children = { 1, 2 } },
		{ .style = { .basis = 1, .grow = 1 } },
		{ .style = { .basis = 1, .grow = 1, .padding = { 0, 40, 0, 0 } } }, // 40 wide from its content alone
	};
	Rect[3] out;

	flex::compute(&n, 0, 100, 50, &out);
	test::eq(out[1].w, 50f);
	test::eq(out[2].w, 50f);
	test::eq(out[2].x, 50f);
}

fn void a_basis_sets_the_start_size_in_a_column_and_a_wider_one_shrinks_in_a_row() {
	Node[3] n = {
		{ .style = { .direction = COLUMN, .align = START }, .children = { 1, 2 } },
		{ .style = { .basis = 30, .width = 10 } },
		{ .style = { .basis = 20, .height = 5, .width = 10 } }, // over the height
	};
	Rect[3] out;
	flex::compute(&n, 0, 100, 100, &out);
	test::eq(out[1].h, 30f);
	test::eq(out[2].h, 20f);
	test::eq(out[2].y, 30f);

	Node[3] row = {
		{ .style = { .align = START }, .children = { 1, 2 } },
		{ .style = { .basis = 80, .height = 10 } },
		{ .style = { .basis = 80, .height = 10 } },
	};
	flex::compute(&row, 0, 100, 10, &out);
	test::eq(out[1].w, 50f);
	test::eq(out[2].w, 50f);
}

fn void a_child_aligns_itself_over_its_parents_align() {
	Node[4] n = {
		{ .style = { .align = START }, .children = { 1, 2, 3 } },
		{ .style = { .width = 10, .height = 10 } },
		{ .style = { .width = 10, .height = 10, .self_align = END } },
		{ .style = { .width = 10, .self_align = STRETCH } },
	};
	Rect[4] out;

	flex::compute(&n, 0, 100, 50, &out);
	@expect(out[1], 0, 0, 10, 10);
	@expect(out[2], 10, 40, 10, 10);
	@expect(out[3], 20, 0, 10, 50);
}

fn void a_negative_margin_pulls_a_child_over_its_sibling() {
	Node[3] n = {
		{ .style = { .align = START }, .children = { 1, 2 } },
		{ .style = { .width = 20, .height = 10 } },
		{ .style = { .width = 20, .height = 10, .margin = { -2, 0, 0, -5 } } },
	};
	Rect[3] out;

	flex::compute(&n, 0, 100, 50, &out);
	@expect(out[2], 15, -2, 20, 10);
	test::eq(out[0].w, 100f);
}

fn void zero_sizes_and_a_zero_basis_are_written_with_zero() {
	Node[4] n = {
		{ .style = { .align = START }, .children = { 1, 2, 3 } },
		{ .style = { .width = flex::ZERO, .height = 10, .padding = { 0, 8, 0, 8 } } }, // 0 wide, though padded
		{ .style = { .basis = flex::ZERO, .grow = 1, .padding = { 0, 30, 0, 0 } } }, // 30 wide from content alone
		{ .style = { .basis = flex::ZERO, .grow = 1 } },
	};
	Rect[4] out;

	flex::compute(&n, 0, 100, 50, &out);
	test::eq(out[1].w, 0f);
	test::eq(out[2].w, 50f); // a zero basis shares the room equally, as CSS flex: 1
	test::eq(out[3].w, 50f);
	test::@check(!flex::is_set(0) && flex::is_set(flex::ZERO) && flex::is_set(3));
}

fn void justify_center_end_and_space_between() {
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

fn void column_align_center() {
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

fn void nested_size_comes_from_content() {
	Node[4] n = {
		{ .style = { .align = START }, .children = { 1 } },
		{ .style = { .direction = COLUMN, .padding = { 2, 3, 2, 3 }, .align = START }, .children = { 2, 3 } },
		{ .style = { .width = 10, .height = 5 } },
		{ .style = { .width = 6, .height = 5 } },
	};
	flex::Rect[4] out;

	flex::compute(&n, 0, 100, 100, &out);
	@expect(out[1], 0, 0, 16, 14);
	@expect(out[2], 3, 2, 10, 5);
	@expect(out[3], 3, 7, 6, 5);
}

fn void a_child_that_grows_from_its_basis_lays_out_its_content_at_its_grown_width() {
	// three equal parts; the first centers 60 px of words, which its basis of 42 would have wrapped
	float total = 60;
	Node[6] n = {
		{ .style = { .width = 300, .align = START }, .children = { 1, 2, 3 } },
		{ .style = { .basis = flex::ZERO, .grow = 1, .min_width = 42 }, .children = { 4 } },
		{ .style = { .basis = flex::ZERO, .grow = 1, .min_width = 42 } },
		{ .style = { .basis = flex::ZERO, .grow = 1, .min_width = 42 } },
		{ .style = { .grow = 1, .justify = CENTER }, .children = { 5 } },
		{ .measure = &fake::words, .data = &total },
	};
	Rect[6] out;

	flex::compute(&n, 0, 300, 100, &out);
	test::eq(out[1].w, 100f);
	test::eq(out[4].w, 100f);
	@expect(out[5], 20, 0, 60, 10); // on one line, centered
}

fn void a_row_is_as_high_as_its_children_grown_from_zero() {
	float total = 100; // one line at the 100 px each child grows to, ten lines at 0
	Node[6] n = {
		{ .style = { .direction = COLUMN, .align = START }, .children = { 1 } },
		{ .style = { .width = 200 }, .children = { 2, 3 } },
		{ .style = { .basis = flex::ZERO, .grow = 1 }, .children = { 4 } },
		{ .style = { .basis = flex::ZERO, .grow = 1 }, .children = { 5 } },
		{ .measure = &fake::words, .data = &total },
		{ .measure = &fake::words, .data = &total },
	};
	Rect[6] out;

	flex::compute(&n, 0, 300, 300, &out);
	test::eq(out[2].w, 100f);
	test::eq(out[1].h, 10f);
}

fn void growing_goes_on_while_children_reach_their_max_width() {
	Node[7] n = {
		{ .style = { .width = 200 }, .children = { 1, 2, 3, 4, 5, 6 } },
		{ .style = { .grow = 1000, .max_width = 1 } },
		{ .style = { .grow = 100, .max_width = 10 } },
		{ .style = { .grow = 10, .max_width = 20 } },
		{ .style = { .grow = 1, .max_width = 30 } },
		{ .style = { .grow = 0.1, .max_width = 40 } },
		{ .style = { .grow = 0.01 } },
	};
	Rect[7] out;

	flex::compute(&n, 0, 200, 100, &out);
	float sum = 0;
	for (int i = 1; i < 7; i++) sum += out[i].w;
	test::eq_approx(sum, 200f, delta: 0.1f);
}

fn void measured_leaf_wraps_to_the_width_it_is_offered() {
	float total = 150;
	Node[3] n = {
		{ .style = { .align = START }, .children = { 1 } },
		{ .style = { .direction = COLUMN, .width = 100, .padding = { 5, 5, 5, 5 } }, .children = { 2 } },
		{ .measure = &fake::words, .data = &total },
	};
	Rect[3] out;

	flex::compute(&n, 0, 300, 300, &out);
	@expect(out[2], 5, 5, 90, 20); // 90 px of words per line, two lines

	n[1].style.width = 0;
	flex::compute(&n, 0, 300, 300, &out);
	@expect(out[2], 5, 5, 150, 10); // offered the whole box: one line
}


fn void scroll_nodes_grow_into_the_space_left_instead_of_taking_their_content_size() {
	Node[5] n = {
		{ .style = { .direction = COLUMN }, .children = { 1, 2 } },
		{ .style = { .height = 40 } },
		{ .style = { .direction = COLUMN, .grow = 1, .scroll = true }, .children = { 3, 4 } },
		{ .style = { .height = 300 } },
		{ .style = { .height = 300 } },
	};
	flex::Rect[5] out;

	flex::compute(&n, 0, 200, 240, &out);
	@expect(out[2], 0, 40, 200, 200); // the rest of the column, not 600
	@expect(out[4], 0, 340, 200, 300); // children keep their size and overflow; the caller clips and scrolls
}

fn void margins_keep_space_around_a_box() {
	Node[3] n = {
		{ .style = { .align = START }, .children = { 1, 2 } },
		{ .style = { .width = 20, .height = 10, .margin = { 4, 6, 0, 2 } } },
		{ .style = { .width = 30, .height = 10 } },
	};
	Rect[3] out;

	flex::compute(&n, 0, 200, 100, &out);
	@expect(out[1], 2, 4, 20, 10);
	@expect(out[2], 28, 0, 30, 10); // 2 + 20 + 6
}

fn void min_and_max_bound_content_grow_and_stretch() {
	Node[4] n = {
		{ .children = { 1, 2, 3 } },
		{ .style = { .grow = 1, .max_width = 30 } },
		{ .style = { .min_width = 25, .max_height = 20 } },
		{ .style = { .grow = 1 } },
	};
	flex::Rect[4] out;

	flex::compute(&n, 0, 200, 50, &out);
	@expect(out[1], 0, 0, 30, 50); // grows, but no wider than 30
	@expect(out[2], 30, 0, 25, 20); // no content, but 25 wide; stretched, but no taller than 20
	@expect(out[3], 55, 0, 145, 50);
}

fn void rows_shrink_children_that_do_not_fit_and_text_wraps_at_the_new_width() {
	float total = 150;
	Node[4] n = {
		{ .style = { .align = START }, .children = { 1, 2, 3 } },
		{ .measure = &fake::words, .data = &total },
		{ .measure = &fake::words, .data = &total },
		{ .style = { .width = 40, .height = 10 } },
	};
	flex::Rect[4] out;

	// 150 + 150 + 40 in 140: the words share the 100 px the fixed box leaves
	flex::compute(&n, 0, 140, 100, &out);
	@expect(out[1], 0, 0, 50, 30); // 50 px of words per line, three lines
	@expect(out[2], 50, 0, 50, 30);
	@expect(out[3], 100, 0, 40, 10);
}

fn void shrinking_stops_at_min_width() {
	float total = 150;
	Node[3] n = {
		{ .style = { .align = START }, .children = { 1, 2 } },
		{ .style = { .min_width = 80 }, .children = { } },
		{ .measure = &fake::words, .data = &total },
	};
	n[1].style.width = 0;
	Rect[3] out;

	flex::compute(&n, 0, 100, 100, &out);
	test::eq(out[1].w, 80); // no content, but at least 80
	test::eq(out[2].w, 20); // takes the rest
	test::eq(out[2].x, 80);
}

fn void an_overlay_takes_no_room_on_the_main_axis() {
	Node[5] n = {
		{ .style = { .direction = COLUMN, .align = START }, .children = { 1 } },
		{ .style = { .align = START }, .children = { 2, 3, 4 } },
		{ .style = { .width = 20, .height = 10 } },
		{ .style = { .width = 1, .height = 30, .overlay = true } },
		{ .style = { .width = 30, .height = 10 } },
	};
	flex::Rect[5] out;

	flex::compute(&n, 0, 200, 100, &out);
	@expect(out[1], 0, 0, 50, 30); // the overlay counts across, not along
	@expect(out[3], 20, 0, 1, 30);
	@expect(out[4], 20, 0, 30, 10); // starts where the overlay does
}

fn void an_overlay_adds_no_gap_and_takes_no_free_space() {
	Node[4] n = {
		{ .style = { .gap = 10, .justify = SPACE_BETWEEN, .align = START }, .children = { 1, 2, 3 } },
		{ .style = { .width = 10, .height = 10, .overlay = true, .grow = 1 } },
		{ .style = { .width = 50, .height = 10 } },
		{ .style = { .width = 50, .height = 10 } },
	};
	flex::Rect[4] out;

	flex::compute(&n, 0, 200, 100, &out);
	@expect(out[1], 0, 0, 10, 10); // does not grow
	@expect(out[2], 0, 0, 50, 10);
	@expect(out[3], 150, 0, 50, 10); // all the free space goes between the two boxes
}

fn void a_wrapping_row_puts_what_does_not_fit_on_the_next_line() {
	// a 100 wide box with a 60 wide wrapping row: 30 and 20 fit on its first line, 40 goes on the second
	Node[5] n = {
		{ .style = { .direction = COLUMN, .align = START }, .children = { 1 } },
		{ .style = { .width = 60, .wrap = true, .gap = 4, .align = START }, .children = { 2, 3, 4 } },
		{ .style = { .width = 30, .height = 10 } },
		{ .style = { .width = 20, .height = 16 } },
		{ .style = { .width = 40, .height = 8 } },
	};
	flex::Rect[5] out;

	flex::compute(&n, 0, 100, 100, &out);
	@expect(out[2], 0, 0, 30, 10);
	@expect(out[3], 34, 0, 20, 16);
	@expect(out[4], 0, 20, 40, 8); // under the taller of the first line, a gap below
	test::eq(out[1].h, 28); // both lines and the gap between
}

fn void lines_of_a_wrapping_row_justify_and_grow_on_their_own() {
	Node[4] n = {
		{ .style = { .wrap = true, .justify = END, .align = START }, .children = { 1, 2, 3 } },
		{ .style = { .width = 60, .height = 10 } },
		{ .style = { .width = 30, .height = 10 } },
		{ .style = { .width = 50, .height = 10, .grow = 1 } },
	};
	flex::Rect[4] out;

	flex::compute(&n, 0, 100, 100, &out);
	@expect(out[1], 10, 0, 60, 10); // justified to the end of its line
	@expect(out[2], 70, 0, 30, 10);
	@expect(out[3], 0, 10, 100, 10); // grows to its own line's width
}

fn void an_overlay_in_a_wrapping_row_counts_in_its_line_height() {
	Node[4] n = {
		{ .style = { .width = 100, .wrap = true, .align = START }, .children = { 1, 2, 3 } },
		{ .style = { .width = 40, .height = 10 } },
		{ .style = { .width = 20, .height = 30, .overlay = true } },
		{ .style = { .width = 80, .height = 10 } },
	};
	flex::Rect[4] out;

	flex::compute(&n, 0, 100, 100, &out);
	test::eq(out[3].y, 30); // below the overlay
}

module flex_test::fake;
import flex, std::math;

// Words of 10 x 10 px, `*data` px of them in total.
fn Size words(void* data, float max_width) {
	float total = *(float*)data;
	float per_line = math::max(10.0f, math::floor(max_width / 10) * 10);
	return { math::min(total, per_line), math::ceil(total / per_line) * 10 };
}
