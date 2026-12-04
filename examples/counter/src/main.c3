module counter;
import cubeui, cubeui::entity, cubeui_sdl3, std::io;

enum CounterMsg {
	INC,
	DEC
}

struct Counter {
	int count;
}

fn void Counter.update(&self, Cx* cx, CounterMsg msg) {
	switch (msg) {
		case INC: self.count++;
		case DEC: if (self.count > 0) self.count--;
	}
	cx.notify();
}

const Style BUTTON = {
	.w = 48,
	.h = 48,
	.rounded = 12,
	.align = CENTER,
	.justify = CENTER,
	.bg = { 0x45, 0x47, 0x5a, 255 },
	.hover = { .bg = { 0x58, 0x5b, 0x70, 255 } },
	.cursor = POINTER,
};

const Color LABEL = { 0xcd, 0xd6, 0xf4, 255 };
const String FONT = "assets/fonts/NotoSansJP.ttf"; // from the repository root, where `c3ro run` is started

fn void Counter.render(&self, Cx* cx) {
	entity::Handle{Counter} me = entity::current(cx);
	cx.@div({ .flex = COLUMN, .gap = 24, .px = 40, .align = START, .bg = cubeui::rgb(0x1e1e2e) }) {
		cx.@div({ .h = 40, .drag = true }) {
		}; // the transparent title bar; the traffic lights are centered in it
		cx.@div({ .gap = 12 }) {
			cx.@div(BUTTON) {
				cx.on_click(me, CounterMsg.DEC);
				cx.text("−", { .color = LABEL, .font_size = 24 });
			};
			cx.@div({ .w = 96, .align = CENTER, .justify = CENTER }) {
				cx.text(string::tformat("%d", self.count), { .color = LABEL, .font_size = 32 });
			};
			cx.@div(BUTTON) {
				cx.on_click(me, CounterMsg.INC);
				cx.text("+", { .color = LABEL, .font_size = 24 });
			};
		};
		cx.@div({ .w = 8 + self.count * 24.0f, .h = 24, .rounded = 6, .bg = cubeui::rgb(0x89b4fa) }) {
		};
	};
}

fn int main() {
	cubeui_sdl3::Window window;
	if (catch cubeui_sdl3::open(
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
