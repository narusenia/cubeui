module qbui::kit::curve_test;
import qbui, qbui::kit::headless;

const Color RED = { 255, 0, 0, 255 };

fn headless::CurveEdit two_curves() {
	headless::CurveEdit e = { .frame = 0.1, .value_step = 1 };
	e.add("x", RED, headless::keyframe(0, 0), headless::keyframe(1, 5), headless::keyframe(2, 0));
	e.add("y", RED, headless::keyframe(0, 10), headless::keyframe(2, 10));
	return e;
}

module qbui::kit::curve_test @test;
import qbui, qbui::kit::headless, std::math;

fn void the_value_at_a_time_follows_each_segments_interpolation() {
	headless::Keyframe[*] keys = {
		headless::keyframe(0, 0, interp: LINEAR),
		headless::keyframe(1, 10, interp: CONSTANT),
		headless::keyframe(2, 20, ease: 0.5),
		headless::keyframe(4, 0, ease: 0.5),
	};
	headless::Curve c = headless::curve("x", RED, keys[..]);
	defer c.free();

	test::eq_approx(c.value_at(-1), 0, delta: 1e-9); // before the first key
	test::eq_approx(c.value_at(0.25), 2.5, delta: 1e-9);
	test::eq_approx(c.value_at(1.5), 10, delta: 1e-9);
	test::eq_approx(c.value_at(9), 0, delta: 1e-9); // after the last key
	// flat handles of equal length make a symmetric ease: halfway in time is halfway in value
	test::eq_approx(c.value_at(3), 10, delta: 1e-6);
	// and the ease starts slow
	test::eq(c.value_at(2.2) > 19, true);

	// a point of the Bézier at s = 0.25 is on the curve
	double[2][4] p = headless::bezier_points(&c.keys[2], &c.keys[3]);
	double s = 0.25;
	double r = 1 - s;
	double t = r * r * r * p[0][0] + 3 * r * r * s * p[1][0] + 3 * r * s * s * p[2][0] + s * s * s * p[3][0];
	double v = r * r * r * p[0][1] + 3 * r * r * s * p[1][1] + 3 * r * s * s * p[2][1] + s * s * s * p[3][1];
	test::eq_approx(c.value_at(t), v, delta: 1e-6);
}

fn void a_box_selects_the_keys_inside_it_and_a_move_snaps_the_held_one() {
	headless::CurveEdit e = two_curves();
	defer e.free();

	e.select_box(0.5, -1, 2.5, 6); // x's keys at 1 and 2, not y's at value 10
	test::eq(e.selected(), (sz)2);
	test::eq(e.curves[0].keys[1].selected, true);
	test::eq(e.curves[0].keys[2].selected, true);
	e.select_box(1.5, 9, 2.5, 11, add: true);
	test::eq(e.selected(), (sz)3);

	e.press_key(0, 1); // already selected: the selection stays and moves
	test::eq(e.move_keys(0.33, 2.4), true);
	test::eq_approx(e.curves[0].keys[1].time, 1.3, delta: 1e-9); // snapped to a frame
	test::eq_approx(e.curves[0].keys[1].value, 7, delta: 1e-9); // and to a whole value
	test::eq_approx(e.curves[0].keys[2].time, 2.3, delta: 1e-9); // moved as far
	test::eq_approx(e.curves[1].keys[1].value, 12, delta: 1e-9);
	test::eq(e.move_keys(0.31, 2.2), false); // snaps to the same place

	// past a neighbor the keys stay in order and the drag keeps holding its key
	e.move_keys(-1.5, 0);
	test::eq_approx(e.curves[0].keys[0].time, -0.5, delta: 1e-9);
	test::eq_approx(e.curves[0].keys[1].time, 0, delta: 1e-9);
	test::eq(e.key, (sz)0);
	e.release();
}

fn void a_press_with_add_toggles_a_key_and_without_it_selects_only_that_key() {
	headless::CurveEdit e = two_curves();
	defer e.free();

	e.press_key(0, 0);
	e.release();
	e.press_key(1, 1, add: true);
	test::eq(e.selected(), (sz)2);
	e.press_key(1, 1, add: true);
	test::eq(e.selected(), (sz)1);
	test::eq(e.drag, headless::CurveDrag.NONE);
	e.press_key(0, 2);
	test::eq(e.selected(), (sz)1);
	test::eq(e.curves[0].keys[2].selected, true);
}

fn void handles_stay_aligned_until_they_are_broken() {
	headless::CurveEdit e = two_curves();
	defer e.free();
	e.curves[0].keys[1] = headless::keyframe(1, 5, ease: 0.2);

	e.press_handle(0, 1, out: true);
	e.move_handle(4, 9); // out = (3, 4): 5 long
	headless::Keyframe k = e.curves[0].keys[1];
	test::eq_approx(k.out_time, 3, delta: 1e-9);
	test::eq_approx(k.out_value, 4, delta: 1e-9);
	test::eq_approx(k.in_time, -3.0 / 5 * 0.2, delta: 1e-9); // opposite, and still 0.2 long
	test::eq_approx(k.in_value, -4.0 / 5 * 0.2, delta: 1e-9);

	e.move_handle(0.5, 5); // an out handle stays after its key
	test::eq_approx(e.curves[0].keys[1].out_time, 0, delta: 1e-9);
	e.release();

	e.press_handle(0, 1, out: false, split: true);
	e.move_handle(0.5, 3);
	k = e.curves[0].keys[1];
	test::eq(k.broken, true);
	test::eq_approx(k.in_time, -0.5, delta: 1e-9);
	test::eq_approx(k.in_value, -2, delta: 1e-9);
	test::eq_approx(k.out_value, 0, delta: 1e-9); // left where it was
}

fn void keys_are_added_on_the_curve_and_deleted_when_selected() {
	headless::CurveEdit e = two_curves();
	defer e.free();

	double before = e.curves[1].value_at(0.98);
	sz at = e.add_key(1, 0.98)!!; // snaps to 1.0
	test::eq(at, (sz)1);
	test::eq_approx(e.curves[1].keys[1].time, 1, delta: 1e-9);
	test::eq_approx(e.curves[1].keys[1].value, before, delta: 1e-9);
	test::eq(@ok(e.add_key(1, 1.01)), false); // a key is there already

	e.select_box(0.9, 0, 1.1, 20);
	test::eq(e.delete_selected(), true);
	test::eq(e.curves[0].keys.len(), (sz)2);
	test::eq(e.curves[1].keys.len(), (sz)2);
	test::eq(e.delete_selected(), false);
}
