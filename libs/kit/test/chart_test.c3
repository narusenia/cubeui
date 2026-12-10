module qbui::kit::chart_test @test;
import qbui, qbui::kit::headless;

fn void ticks_fall_on_round_values() {
	headless::ChartTicks t = headless::chart_ticks(0, 97);
	test::eq(t.start, 0.0);
	test::eq(t.step, 20.0);
	test::eq(t.count, 5);
	t = headless::chart_ticks(-3, 12, 4);
	test::eq(t.start, -5.0);
	test::eq(t.step, 5.0);
	test::eq(t.count, 4);
	test::eq(kit::chart_number(20), "20");
	test::eq(kit::chart_number(2.5), "2.5");
}

fn void the_value_under_the_pointer_is_the_nearest_point_or_band_or_slice() {
	test::eq(headless::chart_index_at(LINE, 0, 5, 100), 0);
	test::eq(headless::chart_index_at(LINE, 60, 5, 100), 2); // points at 0, 25, 50, 75, 100
	test::eq(headless::chart_index_at(LINE, 120, 5, 100), -1);
	test::eq(headless::chart_index_at(BAR, 99, 4, 100), 3); // bands of 25
	test::eq(headless::chart_slice_at({ 1, 1, 2 }, 3.5f), 2); // quarters, then a half from straight down
	test::eq(headless::chart_slice_at({ 1, 1, 2 }, 0.1f), 0);
}

struct Board {
	Handle{kit::ChartView} chart;
}

fn void Board.render(&self, Cx* cx) {
	cx.@div({ .w = 400, .h = 300 }) {
		cx.view(self.chart);
	};
}

fn void the_pointer_over_a_chart_shows_the_values_there_and_a_signal_redraws_it() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
	double[4] visits = { 10, 40, 30, 20 };
	kit::ChartView c = kit::chart(LINE, labels: { "Q1", "Q2", "Q3", "Q4" }, height: 200);
	kit::ChartSeries[1] data = { { .name = "Visits", .values = &visits } };
	c.source = qbui::signal(&app, (kit::ChartSeries[])&data);
	Handle{kit::ChartView} h = qbui::create(&app, c);
	app.set_root(qbui::create{Board}(&app, { h }));
	app.step(400, 300);
	kit::ChartView* chart = h.get(&app);
	float[4] plot = chart.plot();
	test::@check(plot[2] > 0);

	// over the second point of four, a third of the way across
	app.pointer({ .kind = POINTER_MOVE, .x = chart.area.x + plot[0] + plot[2] / 3, .y = chart.area.y + plot[1] + 10 });
	app.step();
	test::eq(chart.hover, 2);
	test::@check(qbui::find_text(app.root_tree(), "Visits  40") != null);

	double[4] more = { 10, 90, 30, 20 };
	kit::ChartSeries[1] updated = { { .name = "Visits", .values = &more } };
	chart.source.set(&app, (kit::ChartSeries[])&updated);
	app.step();
	test::@check(qbui::find_text(app.root_tree(), "Visits  90") != null);
}

fn void a_chart_keeps_copies_of_its_series_and_labels_until_it_is_released() {
	App app;
	app.init(mem);
	defer app.free();
	double[3] values = { 1, 2, 3 };
	String[3] labels = { "a", "b", "c" };
	kit::ChartSeries[1] series = { { .name = "Visits", .values = &values } };
	Handle{kit::ChartView} h = qbui::create(&app, kit::chart(BAR, series[..], labels[..]));
	values[0] = 99;
	labels[0] = "changed";
	kit::ChartView* c = h.get(&app);
	test::eq(c.series[0].values[0], 1.0);
	test::eq(c.series[0].name, "Visits");
	test::eq(c.labels[0], "a");
	h.release(&app)!!; // the copies are freed, or the test's leak check fails
}
