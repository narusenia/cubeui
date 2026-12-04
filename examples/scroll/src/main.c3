module scroll;
import cubeui, cubeui::entity, cubeui_sdl3, std::io;

const String FONT = "assets/fonts/NotoSansJP.ttf"; // from the repository root, where `c3ro run` is started
const int ROWS = 200;

struct List {
	Scroll scroll;
}

fn void List.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN, .bg = cubeui::rgb(0xfafafa) }) {
		cx.@div({ .p = 16, .bg = cubeui::rgb(0x1e66f5) }) {
			cx.text(
				string::tformat("%d rows; scrolled %.0f px", ROWS, self.scroll.y),
				{ .color = cubeui::rgb(0xffffff), .font_size = 18 }
			);
		};

		// rows reach the card's edges; its rounded corners cut them
		cx.@div(
			{
				.flex = COLUMN,
				.grow = 1,
				.m = 12,
				.gap = 1,
				.rounded = 16,
				.bg = cubeui::rgb(0xccd0da),
				.scroll = &self.scroll,
				.scroll_bar = { .color = cubeui::rgb(0x1e66f5) }
			}
		) {
			for (int i = 1; i <= ROWS; i++) {
				Color bg = i % 2 ? cubeui::rgb(0xffffff) : cubeui::rgb(0xeff1f5);
				cx.@div({ .px = 20, .py = 8, .bg = bg, .hover = { .bg = cubeui::rgb(0xdce0e8) } }) {
					cx.text(string::tformat("Row %d", i));
				};
			}
		};
	};
}

fn int main() {
	cubeui_sdl3::Window window;
	if (catch cubeui_sdl3::open(&window, { .title = "scroll", .width = 480, .height = 600 })) return 1;
	defer window.close();

	App app;
	app.init(mem);
	defer app.free();
	if (catch app.load_font(FONT)) {
		io::eprintfn("cannot load %s; run `mise run fonts` first", FONT);
		return 1;
	}

	entity::create{List}(&app, { });
	app.run(&window);
	return 0;
}
