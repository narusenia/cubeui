module views;
import cubeui, std::io;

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
	.pressed = { .bg = { 0x31, 0x32, 0x44, 255 } },
	.cursor = POINTER,
};

// How much "+" adds, shared by every counter. A global: counters read it without a handle, and reading it in
// render renders them again when it changes.
struct Step {
	int by;
}

// What the board tells every counter: a message, since it goes to other entities.
enum CounterMsg {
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
		case RESET: self.count = 0;
	}
}

// Its own button runs a method.
fn void Counter.inc(&self, Cx* cx) => self.count += cx.global(Step)!!.by;

fn void Counter.render(&self, Cx* cx) {
	self.renders++;
	cx.@div({ .flex = COLUMN, .grow = 1, .gap = 12, .p = 16, .rounded = 12, .bg = cubeui::rgb(0x313244) }) {
		cx.text(self.name, { .color = MUTED, .ellipsis = true }); // long names end with "…"
		cx.textf({ .color = LABEL, .font_size = 32 }, "%d", self.count);
		cx.@div(BUTTON, cx.on_click(&Counter.inc)) {
			cx.textf({ .color = LABEL }, "+%d", cx.global(Step)!!.by);
		};
		cx.textf({ .color = MUTED, .font_size = 12 }, "rendered %d times", self.renders);
	};
}

struct Board {
	entity::Handle{Counter}[3] counters;
	int renders;
}

fn void Board.reset_all(&self, Cx* cx) {
	foreach (counter : self.counters) counter.send(cx, CounterMsg.RESET);
	cx.skip_render(); // the counters change, not the board
}

fn void Board.toggle_step(&self, Cx* cx) {
	cubeui::set_global(cx, (Step) { cx.global(Step)!!.by == 1 ? 10 : 1 });
	cx.skip_render(); // the counters read the step, not the board
}

fn void Board.render(&self, Cx* cx) {
	self.renders++;
	cx.@div({ .flex = COLUMN, .gap = 16, .p = 24, .bg = cubeui::rgb(0x1e1e2e) }) {
		cx.@div({ .gap = 16, .align = CENTER }) {
			cx.textf({ .color = MUTED, .grow = 1 }, "board rendered %d times", self.renders);
			cx.@div(BUTTON, cx.on_click(&Board.toggle_step)) {
				cx.text("step 1 / 10", { .color = LABEL });
			};
			cx.@div(BUTTON, cx.on_click(&Board.reset_all)) {
				cx.text("reset all", { .color = LABEL });
			};
		};
		cx.@div({ .gap = 16 }) {
			foreach (counter : self.counters) cx.view(counter);
		};
	};
}

// The sum of the counters, in a window of its own. Reading the counters in render renders it again when one changes,
// whichever window shows that counter.
struct Tally {
	entity::Handle{Counter}[3] counters;
}

fn void Tally.render(&self, Cx* cx) {
	int total;
	foreach (counter : self.counters) total += counter.get(cx)!!.count;
	cx.@div({ .flex = COLUMN, .gap = 8, .p = 24, .justify = CENTER, .bg = cubeui::rgb(0x1e1e2e) }) {
		cx.text("all counters", { .color = MUTED });
		cx.textf({ .color = LABEL, .font_size = 40 }, "%d", total);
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

	cubeui::set_global(&app, (Step) { 1 });
	Board board;
	foreach (i, name : (String[]) { "apples", "pears", "plums picked before the rain on Sunday" }) {
		board.counters[i] = entity::create(&app, { .name = name });
	}
	entity::Handle{Board} root = entity::create(&app, board);
	if (catch app.open_window({ .title = "views", .width = 640, .height = 320 }, root)) return 1;
	entity::Handle{Tally} tally = entity::create(&app, (Tally) { board.counters });
	if (catch app.open_window({ .title = "total", .width = 240, .height = 160 }, tally)) return 1;
	app.run();
	return 0;
}
