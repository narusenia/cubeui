module scroll;
import qbui;

const int ROWS = 200;

struct List {
	Scroll scroll;
}

fn void List.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	cx.@div({ .flex = COLUMN }) {
		cx.@div({ .p = t.space * 3, .bg = t.primary }) {
			cx.textf("%d rows; scrolled %.0f px", ROWS, self.scroll.y, style: { .color = t.on_primary });
		};

		// rows reach the card's edges; its rounded corners cut them
		cx.@div(
			{
				.flex = COLUMN,
				.grow = 1,
				.m = t.space * 2,
				.gap = 1,
				.rounded = t.radius.md,
				.bg = t.border,
				.border = 1,
				.border_color = t.border,
				.scroll = &self.scroll,
				.scroll_bar = { .color = t.muted }
			}
		) {
			for (int i = 1; i <= ROWS; i++) {
				Color bg = i % 2 ? t.surface : t.background;
				cx.@div({ .px = t.space * 3, .py = t.space * 1.5f, .bg = bg, .hover = { .bg = t.border } }) {
					cx.textf("Row %d", i);
				};
			}
		};
	};
}

fn int main() {
	App app;
	app.init(mem);
	defer app.free();
	if (catch app.open_window({ .title = "scroll", .width = 480, .height = 600 }, (List) { })) return 1;
	app.run();
	return 0;
}
