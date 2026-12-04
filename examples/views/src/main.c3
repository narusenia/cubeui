module views;
import cubeui, cubeui::entity, cubeui_sdl3, std::io;

const String FONT = "assets/fonts/NotoSansJP.ttf"; // from the repository root, where `c3ro run` is started
const Color LABEL = { 0xcd, 0xd6, 0xf4, 255 };
const Color MUTED = { 0x93, 0x99, 0xb2, 255 };
const Style BUTTON = {
	.px = 16,
	.h = 40,
	.rounded = 10,
	.align = CENTER,
	.justify = CENTER,
	.bg = { 0x45, 0x47, 0x5a, 255 },
	.hover = { .bg = { 0x58, 0x5b, 0x70, 255 } },
	.cursor = POINTER,
};

enum CounterMsg {
	INC,
	RESET
}

// One counter: a view of its own, placed by the board.
struct Counter {
	String name;
	int count;
	int renders;
}

fn void Counter.update(&self, Cx* cx, CounterMsg msg) {
	switch (msg) {
		case INC: self.count++;
		case RESET: self.count = 0;
	}
	cx.notify();
}

fn void Counter.render(&self, Cx* cx) {
	self.renders++;
	cx.@div({ .flex = COLUMN, .grow = 1, .gap = 12, .p = 16, .rounded = 12, .bg = cubeui::rgb(0x313244) }) {
		cx.text(self.name, { .color = MUTED });
		cx.text(string::tformat("%d", self.count), { .color = LABEL, .font_size = 32 });
		cx.@div(BUTTON) {
			cx.on_click(entity::current{Counter}(cx), CounterMsg.INC);
			cx.text("+1", { .color = LABEL });
		};
		cx.text(string::tformat("rendered %d times", self.renders), { .color = MUTED, .font_size = 12 });
	};
}

enum BoardMsg {
	RESET_ALL
}

struct Board {
	entity::Handle{Counter}[3] counters;
	int renders;
}

fn void Board.update(&self, Cx* cx, BoardMsg msg) {
	switch (msg) {
		case RESET_ALL: foreach (counter : self.counters) counter.send(cx, CounterMsg.RESET);
	}
	cx.notify();
}

fn void Board.render(&self, Cx* cx) {
	self.renders++;
	cx.@div({ .flex = COLUMN, .gap = 16, .p = 24, .bg = cubeui::rgb(0x1e1e2e) }) {
		cx.@div({ .gap = 16, .align = CENTER }) {
			cx.text(string::tformat("board rendered %d times", self.renders), { .color = MUTED, .grow = 1 });
			cx.@div(BUTTON) {
				cx.on_click(entity::current{Board}(cx), BoardMsg.RESET_ALL);
				cx.text("reset all", { .color = LABEL });
			};
		};
		cx.@div({ .gap = 16 }) {
			foreach (counter : self.counters) cx.view(counter);
		};
	};
}

fn int main() {
	cubeui_sdl3::Window window;
	if (catch cubeui_sdl3::open(&window, { .title = "views", .width = 640, .height = 320 })) return 1;
	defer window.close();

	App app;
	app.init(mem);
	defer app.free();
	if (catch app.load_font(FONT)) {
		io::eprintfn("cannot load %s; run `mise run fonts` first", FONT);
		return 1;
	}

	Board board;
	foreach (i, name : (String[]) { "apples", "pears", "plums" }) {
		board.counters[i] = entity::create(&app, { .name = name });
	}
	app.set_root(entity::create{Board}(&app, board));
	app.run(&window);
	return 0;
}
