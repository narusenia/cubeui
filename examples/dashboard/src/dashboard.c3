// A sales dashboard: a year's numbers load on a worker as a resource, a memo filters them by region, and an effect
// hands the result to charts that follow signals.
module dashboard;
import qbui, qbui::kit, synx, std::math, std::time;

// Globals rather than constants: the charts keep these slices, and a slice of a constant points at a copy.
String[12] months = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" };
String[4] quarters = { "Q1", "Q2", "Q3", "Q4" };
String[3] regions = { "North", "South", "West" };

const String[4] REGION_TABS = { "All regions", "North", "South", "West" };
const String[3] YEAR_TABS = { "2024", "2025", "2026" };
const int FIRST_YEAR = 2024;
const double[3] REGION_BASE = { 120, 90, 60 }; // a region's sales in an average month of the first year

// How long a load takes, as a server would; the tests set it to 0.
Duration load_time = 400 * time::MS;

// A year's sales of each region and month, as a server would send them.
struct Sales {
	double[12][3] months; // [region][month]
}

// One month's sales, made up from the year, region and month so that each year looks different.
fn double sale(int year, sz region, sz month) {
	double season = 1 + 0.25 * math::sin(((double)month - 2) * math::PI / 6);
	double growth = 1 + (double)(year - FIRST_YEAR) * 0.12;
	uint hash = (uint)((sz)year * 31 + region * 7 + month) * 2654435761;
	double noise = (double)(hash >> 8 & 0xFF) / 255;
	return math::round(REGION_BASE[region] * season * growth * (0.85 + 0.3 * noise));
}

// Runs as a coroutine on the main thread; the wait stands for a request to a server, and the window goes on meanwhile.
fn Sales? load_sales(int year) {
	if (load_time) synx::sleep(load_time)!;
	Sales sales;
	foreach (r, &region : sales.months) {
		foreach (m, &value : *region) *value = sale(year, r, m);
	}
	return sales;
}

// What the charts show: the loaded year filtered by the chosen region.
struct Shown {
	bool loading; // the year's numbers are on their way; the charts keep the last ones
	double[12] months; // the chosen regions together
	double[4][3] quarters; // [region][quarter], only the chosen regions
	double[3] totals; // [region], every region, for the share
	double total; // the chosen regions
}

struct Dashboard {
	Signal{int} year; // an index into YEAR_TABS
	Signal{int} region; // 0 = all, else an index into regions plus one
	Signal{kit::ChartSeries[]} month_data;
	Signal{kit::ChartSeries[]} quarter_data;
	Signal{kit::ChartSeries[]} share_data;
	Handle{kit::ChartView} by_month;
	Handle{kit::ChartView} by_quarter;
	Handle{kit::ChartView} share;
	// what the signals' series point at, kept here because the charts do not copy it
	double[12] month_values;
	double[4][3] quarter_values;
	double[3] share_values;
	kit::ChartSeries[1] month_series;
	kit::ChartSeries[3] quarter_series;
	kit::ChartSeries[1] share_series;
	double total;
	bool loaded;
}

fn Dashboard new_dashboard(App* app) {
	kit::ChartView by_month = kit::chart(AREA, labels: months[..], height: 180);
	kit::ChartView by_quarter = kit::chart(BAR, labels: quarters[..], height: 180);
	kit::ChartView share = kit::chart(PIE, labels: regions[..], height: 180);
	by_month.source = qbui::signal(app, (kit::ChartSeries[]) { });
	by_quarter.source = qbui::signal(app, (kit::ChartSeries[]) { });
	share.source = qbui::signal(app, (kit::ChartSeries[]) { });
	return {
		.year = qbui::signal(app, (int)YEAR_TABS.len - 1),
		.region = qbui::signal(app, 0),
		.month_data = by_month.source,
		.quarter_data = by_quarter.source,
		.share_data = share.source,
		.by_month = qbui::create(app, by_month),
		.by_quarter = qbui::create(app, by_quarter),
		.share = qbui::create(app, share),
	};
}

// The input of the resource: the year to load.
fn int Dashboard.year_shown(&self, Cx* cx) => FIRST_YEAR + self.year.get(cx);

// The memo: the loaded sales filtered by the chosen region.
fn Shown Dashboard.shown(&self, Cx* cx) {
	Sales? sales = cx.resource(&Dashboard.year_shown, &load_sales, on: COROUTINE);
	if (catch sales) return { .loading = true };
	int chosen = self.region.get(cx);
	Shown s;
	foreach (r, values : sales.months) {
		foreach (v : values) s.totals[r] += v;
		if (chosen && chosen != r + 1) continue;
		foreach (m, v : values) {
			s.months[m] += v;
			s.quarters[r][m / 3] += v;
		}
		s.total += s.totals[r];
	}
	return s;
}

// The effect: copies the memo's numbers where the charts' series point and tells their signals.
fn void Dashboard.publish(&self, Cx* cx) {
	Shown s = cx.memo(&Dashboard.shown);
	if (s.loading) return;
	int chosen = self.region.peek(cx);
	self.month_values = s.months;
	self.quarter_values = s.quarters;
	self.share_values = s.totals;
	self.total = s.total;
	self.loaded = true;

	self.month_series[0] = { .name = "All regions", .values = &self.month_values };
	if (chosen) self.month_series[0] = {
		.name = regions[chosen - 1],
		.values = &self.month_values,
		.color = color_of(cx, (sz)chosen - 1)
	};
	usz count;
	foreach (r, name : regions) {
		if (chosen && chosen != r + 1) continue;
		self.quarter_series[count++] = { .name = name, .values = &self.quarter_values[r], .color = color_of(cx, r) };
	}
	self.share_series[0] = { .name = "Share", .values = &self.share_values };
	self.month_data.set(cx, self.month_series[..]);
	self.quarter_data.set(cx, self.quarter_series[:count]);
	self.share_data.set(cx, self.share_series[..]);
	// set finds the same slices when only the numbers changed
	self.month_data.notify(cx);
	self.quarter_data.notify(cx);
	self.share_data.notify(cx);
}

// A region's color, the same in the bars as in the pie.
fn Color color_of(Cx* cx, sz region) {
	kit::ChartLook look = kit::chart_look(cx.theme());
	return look.palette[region % look.palette.len];
}

fn void Dashboard.pick_year(&self, Cx* cx, usz index) => self.year.set(cx, (int)index);

fn void Dashboard.pick_region(&self, Cx* cx, usz index) => self.region.set(cx, (int)index);

fn void Dashboard.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	cx.effect(&Dashboard.publish);
	Shown s = cx.memo(&Dashboard.shown);
	cx.@div({ .flex = COLUMN, .gap = t.space * 4, .p = t.space * 6, .bg = t.background, .grow = 1 }) {
		cx.@div({ .flex = ROW, .align = CENTER, .gap = t.space * 4 }) {
			cx.text("Sales", { .font_size = t.font_size.md * 1.5f });
			kit::@tabs(cx, YEAR_TABS[..], (usz)self.year.get(cx), &Dashboard.pick_year);
			kit::@tabs(cx, REGION_TABS[..], (usz)self.region.get(cx), &Dashboard.pick_region);
			if (s.loading) kit::spinner(cx);
		};
		cx.@div({ .flex = ROW, .gap = t.space * 4 }) {
			tile(cx, "Total", kit::chart_number(self.total));
			tile(cx, "Average month", kit::chart_number(math::round(self.total / 12)));
			tile(cx, "Best month", self.loaded ? months[best_month(self.month_values[..])] : "");
			cx.@div(card(t, { .grow = 1, .gap = t.space })) {
				cx.text("Trend", { .color = t.muted });
				kit::sparkline(cx, self.month_values[..], { .h = 28 });
			};
		};
		panel(cx, "By month", self.by_month, { });
		cx.@div({ .flex = ROW, .gap = t.space * 4 }) {
			panel(cx, "By quarter", self.by_quarter, { .grow = 1 });
			panel(cx, "Share of each region", self.share, { .w = 280 });
		};
	};
}

// A number with its name, in a card.
fn void tile(Cx* cx, String name, String value) {
	Theme* t = cx.theme();
	cx.@div(card(t, { .w = 160, .gap = t.space })) {
		cx.text(name, { .color = t.muted });
		cx.text(value, { .font_size = t.font_size.md * 1.5f });
	};
}

// A chart with a title, in a card.
fn void panel(Cx* cx, String title, Handle{kit::ChartView} chart, Style style) {
	Theme* t = cx.theme();
	cx.@div(card(t, style)) {
		cx.text(title, { .color = t.muted });
		cx.view(chart);
	};
}

fn Style card(Theme* t, Style style) {
	style.flex = COLUMN;
	style.p = t.space * 4;
	style.bg = t.surface;
	style.border = 1;
	style.border_color = t.border;
	style.rounded = t.radius.md;
	return style;
}

fn sz best_month(double[] values) {
	sz best;
	foreach (i, v : values) {
		if (v > values[best]) best = i;
	}
	return best;
}
