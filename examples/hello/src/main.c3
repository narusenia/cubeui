module hello;
import cubeui, std::io;

const String FONT = "assets/fonts/NotoSansJP.ttf"; // from the repository root, where `c3ro run` is started
const Style CARD = { .w = 160, .h = 100 }; // splatted into each card's style, which adds its own fields

struct Hello {
	int unused;
}

fn void Hello.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN, .bg = cubeui::rgb(0x1e1e2e), .p = 40, .gap = 24, .align = START }) {
		cx.text("hello, cubeui", { .font_size = 32, .color = cubeui::rgb(0xcdd6f4) });
		cx.@div({ .gap = 24 }) {
			cx.box({ ...CARD, .bg = cubeui::rgb(0x89b4fa), .rounded = 16 });
			cx.box(
				{
					...CARD,
					.bg = cubeui::rgb(0x313244),
					.rounded = 8,
					.border = 3,
					.border_color = cubeui::rgb(0xf38ba8)
				}
			);
			cx.box(
				{
					...CARD,
					.bg = cubeui::rgb(0xa6e3a1),
					.rounded = 24,
					.shadow = { .y = 8, .blur = 16, .color = { 0, 0, 0, 160 } }
				}
			);
		};
	};
}

fn int main() {
	Window window;
	if (catch cubeui::open_window(&window, { .title = "hello", .width = 640, .height = 400 })) return 1;
	defer window.close();

	App app;
	app.init(mem);
	defer app.free();
	if (catch app.load_font(FONT)) {
		io::eprintfn("cannot load %s; run `mise run fonts` first", FONT);
		return 1;
	}

	entity::create{Hello}(&app, { });
	app.run(&window);
	return 0;
}
