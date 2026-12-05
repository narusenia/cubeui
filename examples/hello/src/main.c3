module hello;
import cubeui, std::io;

const String FONT = "assets/fonts/NotoSansJP.ttf"; // from the repository root, where `c3ro run` is started
const Style CARD = { .w = 160, .h = 100 }; // splatted into each card's style, which adds its own fields

struct Hello {
	int unused;
}

fn void Hello.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	cx.@div({ .flex = COLUMN, .bg = t.background, .p = t.space * 8, .gap = t.space * 4, .align = START }) {
		cx.text("hello, cubeui", { .font_size = t.font_size * 2 });
		cx.@div({ .gap = t.space * 4 }) {
			cx.box({ ...CARD, .bg = t.primary, .rounded = t.radius });
			cx.box({ ...CARD, .bg = t.surface, .rounded = t.radius, .border = 1, .border_color = t.border });
			cx.box(
				{
					...CARD,
					.bg = t.surface,
					.rounded = t.radius,
					.shadow = { .y = 4, .blur = 12, .color = { 0, 0, 0, 40 } }
				}
			);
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

	entity::Handle{Hello} root = entity::create(&app, (Hello) { });
	if (catch app.open_window({ .title = "hello", .width = 640, .height = 400 }, root)) return 1;
	app.follow_system_theme(); // LIGHT or DARK, as the system appearance asks
	app.run();
	return 0;
}
