module text::raster_test @test;
import text;

macro char[] square(float x0, float y0, float x1, float y1, uint size) {
	Raster r;
	r.init(tmem, size, size);
	r.move_to(x0, y0);
	r.line_to(x1, y0);
	r.line_to(x1, y1);
	r.line_to(x0, y1);

	char[] out = mem::temp_array(char, (sz)size * size);
	r.fill(out);
	return out;
}

fn void pixel_aligned_square_is_solid_inside_and_empty_outside() {
	@pool() {
		char[] p = square(1, 1, 3, 3, 4);
		test::@check(p[1 * 4 + 1] == 255 && p[2 * 4 + 2] == 255);
		test::@check(p[0] == 0 && p[3 * 4 + 3] == 0 && p[1 * 4 + 3] == 0);
	};
}

fn void half_pixel_edges_get_partial_coverage() {
	@pool() {
		char[] p = square(0.5, 0.5, 2.5, 2.5, 3);
		test::@check(p[0] == 64, "corner %d", p[0]); // a quarter of the pixel
		test::@check(p[1] == 128, "edge %d", p[1]); // half of the pixel
		test::@check(p[1 * 3 + 1] == 255);
	};
}

fn void winding_direction_does_not_matter() {
	@pool() {
		test::@check(square(3, 3, 1, 1, 4)[1 * 4 + 1] == 255);
	};
}

fn void curves_stay_inside_their_control_box() {
	@pool() {
		Raster r;
		r.init(tmem, 8, 8);
		r.move_to(1, 7);
		r.quadratic_to(4, -5, 7, 7); // peaks at y = 1

		char[] out = mem::temp_array(char, 64);
		r.fill(out);

		test::@check(out[0 * 8 + 4] == 0, "above the peak %d", out[4]);
		test::@check(out[5 * 8 + 4] == 255);
	};
}

fn void even_odd_leaves_a_hole_where_nonzero_fills() {
	@pool() {
		Raster r;
		r.init(tmem, 8, 8);
		foreach (inset : (float[]) { 1, 3 }) {
			// both squares wind the same way
			r.move_to(inset, inset);
			r.line_to(8 - inset, inset);
			r.line_to(8 - inset, 8 - inset);
			r.line_to(inset, 8 - inset);
		}
		char[] nonzero = mem::temp_array(char, 64);
		char[] even_odd = mem::temp_array(char, 64);
		Raster copy = r;
		copy.acc = mem::temp_array(float, r.acc.len);
		copy.acc[..] = r.acc[..];
		r.fill(nonzero);
		copy.fill(even_odd, even_odd: true);

		test::eq(nonzero[4 * 8 + 4], 255);
		test::eq(even_odd[4 * 8 + 4], 0);
		test::eq(even_odd[2 * 8 + 2], 255);
	};
}

fn void an_edge_that_rounds_past_the_left_side_stays_in_the_raster() {
	@pool() {
		float[] cells = mem::temp_array(float, 4 * 4 + 2); // one cell before the raster to catch a stray write
		Raster r = { .width = 4, .height = 4, .acc = cells[1..] };
		r.move_to(1, -2);
		r.line_to(0, 1);
		r.line_to(0, 4);
		r.line_to(1, 4);
		char[] out = mem::temp_array(char, 16);
		r.fill(out);
		test::eq(cells[0], 0);
	};
}
