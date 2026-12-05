module counter;
import cubeui, std::io;

struct Counter {
	int count;
}

// The buttons run these methods; the counter renders again after each.
fn void Counter.inc(&self, Cx* cx) => self.count++;

fn void Counter.dec(&self, Cx* cx) {
	if (self.count > 0) self.count--;
}

const Style BUTTON = {
	.w = 48,
	.h = 48,
	.rounded = 12,
	.align = CENTER,
	.justify = CENTER,
	.bg = { 0x45, 0x47, 0x5a, 255 },
	.hover = { .bg = { 0x58, 0x5b, 0x70, 255 } },
	.pressed = { .bg = { 0x31, 0x32, 0x44, 255 } },
	.cursor = POINTER,
};

const Color LABEL = { 0xcd, 0xd6, 0xf4, 255 };
const String FONT = "assets/fonts/NotoSansJP.ttf"; // from the repository root, where `c3ro run` is started

fn void Counter.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN, .gap = 24, .px = 40, .align = START, .bg = cubeui::rgb(0x1e1e2e) }) {
		cx.box({ .h = 40, .drag = true }); // the transparent title bar; the traffic lights are centered in it
		cx.@div({ .gap = 12 }) {
			cx.@div(BUTTON) {
				cx.on_click(&Counter.dec);
				cx.text("−", { .color = LABEL, .font_size = 24 });
			};
			cx.@div({ .w = 96, .align = CENTER, .justify = CENTER }) {
				cx.textf({ .color = LABEL, .font_size = 32 }, "%d", self.count);
			};
			cx.@div(BUTTON) {
				cx.on_click(&Counter.inc);
				cx.text("+", { .color = LABEL, .font_size = 24 });
			};
		};
		// the bar moves to its new width over 200 ms whenever the count changes
		float w = cx.tween(8 + self.count * 24.0f, cubeui::ms(200));
		cx.box({ .w = w, .h = 24, .rounded = 6, .bg = cubeui::rgb(0x89b4fa) });
	};
}

fn int main() {
	Window window;
	if (catch cubeui::open_window(
		&window,
		{ .title = "counter", .width = 640, .height = 260, .titlebar = TRANSPARENT, .traffic_lights = { 16, 13 } }
	)) return 1;
	defer window.close();

	App app;
	app.init(mem);
	defer app.free();
	if (catch app.load_font(FONT)) {
		io::eprintfn("cannot load %s; run `mise run fonts` first", FONT);
		return 1;
	}

	entity::create{Counter}(&app, { });
	app.run(&window);
	return 0;
}
