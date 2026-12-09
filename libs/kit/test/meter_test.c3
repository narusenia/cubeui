module qbui::kit::meter_test @test;
import qbui, qbui::kit::headless, std::time;

fn void the_meter_has_zones_and_holds_its_peak_before_it_falls() {
	headless::LevelMeter m = headless::level_meter(-60, yellow: -12, red: -3, hold: time::SEC);
	test::eq(m.zone(-20), headless::MeterZone.GREEN);
	test::eq(m.zone(-12), headless::MeterZone.YELLOW);
	test::eq(m.zone(-1), headless::MeterZone.RED);
	test::eq_approx(m.fraction(-30), 0.5f, delta: 1e-6);
	test::eq_approx(m.fraction(-90), 0f, delta: 1e-6);

	m.feed(-6, (Duration)0);
	m.feed(-20, 500 * time::MS); // within the hold: the peak stays
	test::eq_approx(m.level, -20f, delta: 1e-6);
	test::eq_approx(m.peak, -6f, delta: 1e-6);
	m.feed(-3, 700 * time::MS); // higher: the peak rises at once
	test::eq_approx(m.peak, -3f, delta: 1e-6);
	m.feed(-30, 1800 * time::MS); // the hold is over: the peak falls to the level
	test::eq_approx(m.peak, -30f, delta: 1e-6);
	m.feed(12, 1900 * time::MS); // above full scale shows as 0
	test::eq_approx(m.level, 0f, delta: 1e-6);
}

fn void a_waveform_reduces_samples_to_the_lowest_and_highest_of_each_column() {
	float[*] samples = { 0, 0.5, -0.25, 1, -1, 0.2, 0.1, 0.3 };
	float[2][4] columns;
	headless::reduce_waveform(samples[..], 0, 2, columns[..]); // two samples a column
	test::eq(columns[0], (float[2]) { 0, 0.5 });
	test::eq(columns[1], (float[2]) { -0.25, 1 });
	test::eq(columns[2], (float[2]) { -1, 0.2 });
	test::eq(columns[3], (float[2]) { 0.1, 0.3 });

	// zoomed in: half a sample a column, each column on the sample it falls on; past the end is 0
	float[2][3] near;
	headless::reduce_waveform(samples[..], 6, 0.5, near[..]);
	test::eq(near[0], (float[2]) { 0.1, 0.1 });
	test::eq(near[1], (float[2]) { 0.1, 0.1 });
	test::eq(near[2], (float[2]) { 0.3, 0.3 });
	float[2][2] after;
	headless::reduce_waveform(samples[..], 10, 1, after[..]);
	test::eq(after[1], (float[2]) { 0, 0 });
}
