module scroll;
import cubeui, std::io;

const String FONT = "assets/fonts/NotoSansJP.ttf"; // from the repository root, where `c3ro run` is started
const int ROWS = 200;

struct List {
	Scroll scroll;
}

fn void List.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	cx.@div({ .flex = COLUMN, .bg = t.background }) {
		cx.@div({ .p = t.space * 3, .bg = t.primary }) {
			cx.textf({ .color = t.on_primary }, "%d rows; scrolled %.0f px", ROWS, self.scroll.y);
		};

		// rows reach the card's edges; its rounded corners cut them
		cx.@div(
			{
				.flex = COLUMN,
				.grow = 1,
				.m = t.space * 2,
				.gap = 1,
				.rounded = t.radius,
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
					cx.textf({ }, "Row %d", i);
				};
			}
		};
	};
}

fn int main() {
	App app;
	app.init(mem);
	defer app.free();
	if (catch app.load_font(FONT)) {
		io::eprintfn("cannot load %s; run `mise run fonts` first", FONT);
		return 1;
	}

	entity::Handle{List} root = entity::create(&app, (List) { });
	if (catch app.open_window({ .title = "scroll", .width = 480, .height = 600 }, root)) return 1;
	app.follow_system_theme(); // LIGHT or DARK, as the system appearance asks
	app.run();
	return 0;
}
