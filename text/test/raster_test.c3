module text::raster_test @test;
import text;

macro char[] square(float x0, float y0, float x1, float y1, uint size)
{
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

fn void pixel_aligned_square_is_solid_inside_and_empty_outside()
{
	@pool()
	{
		char[] p = square(1, 1, 3, 3, 4);
		test::@check(p[1 * 4 + 1] == 255 && p[2 * 4 + 2] == 255);
		test::@check(p[0] == 0 && p[3 * 4 + 3] == 0 && p[1 * 4 + 3] == 0);
	};
}

fn void half_pixel_edges_get_partial_coverage()
{
	@pool()
	{
		char[] p = square(0.5, 0.5, 2.5, 2.5, 3);
		test::@check(p[0] == 64, "corner %d", p[0]);       // a quarter of the pixel
		test::@check(p[1] == 128, "edge %d", p[1]);        // half of the pixel
		test::@check(p[1 * 3 + 1] == 255);
	};
}

fn void winding_direction_does_not_matter()
{
	@pool()
	{
		test::@check(square(3, 3, 1, 1, 4)[1 * 4 + 1] == 255);
	};
}

fn void curves_stay_inside_their_control_box()
{
	@pool()
	{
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
