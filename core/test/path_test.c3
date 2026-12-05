module cubeui::path_test @test;
import cubeui, std::collections::list, std::math, text;

// Twice the signed area of the triangles: the area they cover, when none overlap.
macro float area(float[<2>][] t) {
	float sum = 0;
	for (sz i = 0; i + 2 < t.len; i += 3) {
		float[<2>] u = t[i + 1] - t[i];
		float[<2>] v = t[i + 2] - t[i];
		sum += math::abs(u.x * v.y - u.y * v.x) / 2;
	}
	return sum;
}

macro Path @square(float x0, float y0, float x1, float y1) {
	Path p;
	p.init(tmem);
	p.move_to(x0, y0);
	p.line_to(x1, y0);
	p.line_to(x1, y1);
	p.line_to(x0, y1);
	p.close();
	return p;
}

fn void a_square_becomes_two_triangles_of_its_area() {
	@pool() {
		Path p = @square(0, 0, 10, 10);
		Polyline line;
		line.init(tmem);
		p.flatten(&line);
		List{float[<2>]} t;
		t.tinit();
		line.triangles(&t);
		test::eq(t.len(), 6);
		test::@check(math::abs(area(t.array_view()) - 100) < 0.01f);
	};
}

fn void nested_squares_fill_by_the_rule() {
	@pool() {
		Path p = @square(0, 0, 10, 10);
		p.move_to(3, 3); // the same direction as the outer square
		p.line_to(7, 3);
		p.line_to(7, 7);
		p.line_to(3, 7);
		p.close();
		Polyline line;
		line.init(tmem);
		p.flatten(&line);
		List{float[<2>]} nonzero;
		nonzero.tinit();
		line.triangles(&nonzero);
		List{float[<2>]} even_odd;
		even_odd.tinit();
		line.triangles(&even_odd, EVEN_ODD);
		test::@check(math::abs(area(nonzero.array_view()) - 100) < 0.01f);
		test::@check(math::abs(area(even_odd.array_view()) - 84) < 0.01f);
	};
}

fn void a_self_crossing_bow_tie_is_cut_at_the_crossing() {
	@pool() {
		Path p;
		p.init(tmem);
		p.move_to(0, 0);
		p.line_to(10, 10);
		p.line_to(10, 0);
		p.line_to(0, 10);
		p.close();
		Polyline line;
		line.init(tmem);
		p.flatten(&line);
		List{float[<2>]} t;
		t.tinit();
		line.triangles(&t);
		test::@check(math::abs(area(t.array_view()) - 50) < 0.01f, "area %f", area(t.array_view()));
	};
}

fn void a_full_arc_is_a_circle() {
	@pool() {
		Path p;
		p.init(tmem);
		p.arc(0, 0, 10, 0, 2 * (float)math::PI);
		p.close();
		Polyline line;
		line.init(tmem);
		p.flatten(&line, flatness: 0.01f);
		foreach (q : line.points) test::@check(math::abs(q.length() - 10) < 0.02f, "radius %f", q.length());
		List{float[<2>]} t;
		t.tinit();
		line.triangles(&t);
		test::@check(math::abs(area(t.array_view()) - 100 * (float)math::PI) < 0.5f);
	};
}

fn void an_svg_arc_ends_where_it_was_asked_to() {
	@pool() {
		Path p;
		p.init(tmem);
		p.move_to(0, 0);
		p.arc_to(5, 5, 0, false, true, 10, 0); // clockwise on screen from the left end: the half circle above the line
		Polyline line;
		line.init(tmem);
		p.flatten(&line);
		float[<2>] last = line.points[line.points.len() - 1];
		test::@check(math::abs(last.x - 10) < 0.01f && math::abs(last.y) < 0.01f);
		float lowest = 0;
		foreach (q : line.points) lowest = math::min(lowest, q.y);
		test::@check(math::abs(lowest + 5) < 0.1f, "lowest %f", lowest);
	};
}

fn void a_stroked_line_rasterizes_as_wide_as_asked() {
	@pool() {
		Path p;
		p.init(tmem);
		p.move_to(2, 8);
		p.line_to(14, 8);
		Polyline line;
		line.init(tmem);
		p.flatten(&line);
		Polyline outline;
		outline.init(tmem);
		line.stroke_outline(&outline, 4);

		text::Raster r;
		r.init(tmem, 16, 16);
		outline.rasterize(&r);
		char[] px = mem::temp_array(char, 256);
		r.fill(px);
		test::eq(px[8 * 16 + 8], 255); // on the line
		test::eq(px[6 * 16 + 8], 255); // a pixel inside its edge
		test::eq(px[5 * 16 + 8], 0); // past its edge
	};
}

fn void a_line_on_an_empty_path_starts_it_and_circles_are_contours_of_their_own() {
	@pool() {
		Path p;
		p.init(tmem);
		p.line_to(0, 0); // no pen yet: the start
		p.line_to(10, 0);
		p.line_to(10, 10);
		p.close();
		p.circle(50, 50, 5);
		Polyline line;
		line.init(tmem);
		p.flatten(&line);
		test::eq(line.runs.len(), 2);
		test::@check(line.runs[0].closed && line.runs[1].closed);
		List{float[<2>]} t;
		t.tinit();
		line.triangles(&t);
		float expected = 50 + (float)math::PI * 25;
		// the flattened circle is a polygon inside it, a little smaller
		test::@check(math::abs(area(t.array_view()) - expected) < 4, "area %f", area(t.array_view()));
	};
}

fn void alpha_keeps_the_channels() {
	test::@check(cubeui::rgb(0x102030).alpha(48) == (Color) { 0x10, 0x20, 0x30, 48 });
}

fn void a_curve_without_move_to_starts_at_the_offset() {
	@pool() {
		Path p;
		p.init(tmem);
		p.quad_to(5, 0, 10, 10);
		Polyline line;
		line.init(tmem);
		p.flatten(&line, offset: { 100, 200 });
		test::@check(line.points[0] == (float[<2>]) { 100, 200 }, "first point %s", line.points[0]);
	};
}
