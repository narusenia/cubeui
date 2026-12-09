module qbui::kit::color_test @test;
import qbui, qbui::kit::headless;

fn void colors_round_trip_through_hsva_and_hex() {
	foreach (Color c : (Color[*]) {
		{ 255, 0, 0, 255 },
		{ 18, 52, 86, 255 },
		{ 0, 0, 0, 0 },
		{ 200, 200, 200, 128 },
		{ 1, 254, 99, 7 }
	}) {
		test::eq(headless::hsva_of(c).color(), c);
		test::eq(headless::parse_hex(headless::hex_of(c))!!, c);
	}
	headless::Hsva red = headless::hsva_of({ 255, 0, 0, 255 });
	test::eq_approx(red.h, 0f, delta: 1e-4);
	test::eq_approx(red.s, 1f, delta: 1e-4);
	test::eq_approx(headless::hsva_of({ 0, 0, 255, 255 }).h, 240f, delta: 1e-4);
	test::eq(headless::hex_of({ 18, 52, 86, 255 }), "#123456");
	test::eq(headless::hex_of({ 18, 52, 86, 128 }), "#12345680");
	test::eq(headless::parse_hex(" f80 ")!!, (Color) { 255, 136, 0, 255 });
	test::eq(headless::parse_hex("#F808")!!, (Color) { 255, 136, 0, 136 });
	test::eq(@ok(headless::parse_hex("#12345")), false);
	test::eq(@ok(headless::parse_hex("zz0000")), false);
}

fn void a_gray_keeps_the_hue_and_black_the_saturation() {
	headless::Hsva h = { 200, 0.5, 0.8, 1 };
	h.set_color({ 128, 128, 128, 255 });
	test::eq_approx(h.h, 200f, delta: 1e-4);
	test::eq_approx(h.s, 0f, delta: 1e-4);
	h = { 200, 0.5, 0.8, 1 };
	h.set_color({ 0, 0, 0, 255 });
	test::eq_approx(h.s, 0.5f, delta: 1e-4);
	test::eq_approx(h.v, 0f, delta: 1e-4);
}

fn void stops_are_added_in_the_gradients_color_moved_in_order_and_removed() {
	Gradient g = qbui::linear_gradient(90, { { { 0, 0, 0, 255 }, 0 }, { { 255, 255, 255, 255 }, 1 } });
	int i = headless::gradient_add_stop(&g, 0.5)!!;
	test::eq(i, 1);
	test::eq(g.stops[1].color, (Color) { 128, 128, 128, 255 }); // halfway from black to white
	test::eq(headless::gradient_add_stop(&g, 0.25)!!, 1);
	Gradient full = g;
	for (int n = 0; n < qbui::GRADIENT_STOPS - 4; n++) headless::gradient_add_stop(&full, 0.6f + n * 0.05f)!!;
	test::eq(@ok(headless::gradient_add_stop(&full, 0.75)), false); // GRADIENT_STOPS is the most

	// the stop at 0.25 moved past the one at 0.5 and up to 1 lands before the stop already at 1
	test::eq(headless::gradient_move_stop(&g, 1, 1.5), 2);
	test::eq_approx(g.stops[2].at, 1f, delta: 1e-6);
	for (int j = 1; j < g.count; j++) test::@check(g.stops[j - 1].at <= g.stops[j].at, "in order");

	test::eq(headless::gradient_remove_stop(&g, 0), true);
	test::eq(headless::gradient_remove_stop(&g, 0), true);
	test::eq(g.count, 2);
	test::eq(headless::gradient_remove_stop(&g, 0), false); // two stay
}
