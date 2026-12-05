module cubeui::ease_test @test;
import cubeui, std::math;

macro void @near(float got, float want) {
	test::@check(math::abs(got - want) < 1e-4, "got %f, want %f", got, want);
}

fn void every_curve_starts_at_0_and_ends_at_1() {
	foreach (curve : EaseCurve::values) {
		Ease e = { .curve = curve, .x1 = 0.42, .x2 = 0.58, .y2 = 1 };
		@near(e.at(0), 0);
		@near(e.at(1), 1);
	}
}

fn void curves_match_their_formulas_at_fixed_times() {
	@near(ease::LINEAR.at(0.25), 0.25);
	@near(ease::OUT_CUBIC.at(0.5), 0.875);
	@near(ease::IN_OUT_QUAD.at(0.25), 0.125);
	@near(ease::IN_OUT_QUAD.at(0.75), 0.875);
	@near(ease::IN_SINE.at(0.5), 1 - math::sqrt(2f) / 2);
	@near(ease::IN_EXPO.at(0.5), 0.03125);
	@near(ease::OUT_BACK.at(0.5), 1.0876975);
}

fn void progress_outside_0_to_1_is_clamped() {
	@near(ease::OUT_CUBIC.at(-1), 0);
	@near(ease::OUT_CUBIC.at(2), 1);
}

fn void bezier_curves_match_css() {
	@near(ease::bezier(0.25, 0.25, 0.75, 0.75).at(0.3), 0.3); // on the diagonal: linear
	@near(ease::STANDARD.at(0.5), 0.8024034); // CSS `ease` halfway
}
