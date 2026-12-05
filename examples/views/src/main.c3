module views;
import cubeui, std::io;

const String FONT = "assets/fonts/NotoSansJP.ttf"; // from the repository root, where `c3ro run` is started

fn Style button(Theme* t) {
	return {
		.px = t.space * 3,
		.h = t.space * 7,
		.rounded = t.radius,
		.align = CENTER,
		.justify = CENTER,
		.bg = t.surface,
		.border = 1,
		.border_color = t.border,
		.hover = { .bg = t.border },
		.pressed = { .bg = t.background },
		.cursor = POINTER,
	};
}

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
	Theme* t = cx.theme();
	cx.@div(
		{
			.flex = COLUMN,
			.grow = 1,
			.gap = t.space * 2,
			.p = t.space * 3,
			.rounded = t.radius,
			.bg = t.surface,
			.border = 1,
			.border_color = t.border
		}
	) {
		cx.text(self.name, { .color = t.muted, .ellipsis = true }); // long names end with "…"
		cx.textf({ .font_size = t.font_size * 2 }, "%d", self.count);
		cx.@div(button(t), cx.on_click(&Counter.inc)) {
			cx.textf({ }, "+%d", cx.global(Step)!!.by);
		};
		cx.textf({ .color = t.muted, .font_size = t.font_size * 0.85f }, "rendered %d times", self.renders);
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
	Theme* t = cx.theme();
	cx.@div({ .flex = COLUMN, .gap = t.space * 3, .p = t.space * 4, .bg = t.background }) {
		cx.@div({ .gap = 16, .align = CENTER }) {
			cx.textf({ .color = t.muted, .grow = 1 }, "board rendered %d times", self.renders);
			cx.@div(button(t), cx.on_click(&Board.toggle_step)) {
				cx.text("step 1 / 10");
			};
			cx.@div(button(t), cx.on_click(&Board.reset_all)) {
				cx.text("reset all");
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
	Theme* t = cx.theme();
	cx.@div({ .flex = COLUMN, .gap = t.space * 2, .p = t.space * 4, .justify = CENTER, .bg = t.background }) {
		cx.text("all counters", { .color = t.muted });
		cx.textf({ .font_size = t.font_size * 3 }, "%d", total);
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
	app.follow_system_theme(); // LIGHT or DARK, as the system appearance asks
	app.run();
	return 0;
}
