module views;
import cubeui, cubeui::entity, std::io;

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

// How much "+" adds, shared by every counter. A global: counters read it without a handle, and reading it in
// render renders them again when it changes.
struct Step {
	int by;
}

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
		case INC: self.count += cx.global(Step)!!.by;
		case RESET: self.count = 0;
	}
	cx.notify();
}

fn void Counter.render(&self, Cx* cx) {
	self.renders++;
	cx.@div({ .flex = COLUMN, .grow = 1, .gap = 12, .p = 16, .rounded = 12, .bg = cubeui::rgb(0x313244) }) {
		cx.text(self.name, { .color = MUTED, .ellipsis = true }); // long names end with "…"
		cx.text(string::tformat("%d", self.count), { .color = LABEL, .font_size = 32 });
		cx.@div(BUTTON) {
			cx.on_click(entity::current{Counter}(cx), CounterMsg.INC);
			cx.text(string::tformat("+%d", cx.global(Step)!!.by), { .color = LABEL });
		};
		cx.text(string::tformat("rendered %d times", self.renders), { .color = MUTED, .font_size = 12 });
	};
}

enum BoardMsg {
	RESET_ALL,
	TOGGLE_STEP,
}

struct Board {
	entity::Handle{Counter}[3] counters;
	int renders;
}

fn void Board.update(&self, Cx* cx, BoardMsg msg) {
	switch (msg) {
		case RESET_ALL: foreach (counter : self.counters) counter.send(cx, CounterMsg.RESET);
		case TOGGLE_STEP: cubeui::set_global(cx, (Step) { cx.global(Step)!!.by == 1 ? 10 : 1 });
	}
	cx.notify();
}

fn void Board.render(&self, Cx* cx) {
	self.renders++;
	cx.@div({ .flex = COLUMN, .gap = 16, .p = 24, .bg = cubeui::rgb(0x1e1e2e) }) {
		cx.@div({ .gap = 16, .align = CENTER }) {
			cx.text(string::tformat("board rendered %d times", self.renders), { .color = MUTED, .grow = 1 });
			cx.@div(BUTTON) {
				cx.on_click(entity::current{Board}(cx), BoardMsg.TOGGLE_STEP);
				cx.text("step 1 / 10", { .color = LABEL });
			};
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
	Window window;
	if (catch cubeui::open_window(&window, { .title = "views", .width = 640, .height = 320 })) return 1;
	defer window.close();

	App app;
	app.init(mem);
	defer app.free();
	if (catch app.load_font(FONT)) {
		io::eprintfn("cannot load %s; run `mise run fonts` first", FONT);
		return 1;
	}

	cubeui::set_global(&app, (Step) { 1 });
	Board board;
	foreach (i, name : (String[]) { "apples", "pears", "plums picked before the rain on Sunday" }) {
		board.counters[i] = entity::create(&app, { .name = name });
	}
	app.set_root(entity::create{Board}(&app, board));
	app.run(&window);
	return 0;
}
