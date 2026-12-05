module tasks;
import cubeui, cubeui::entity, std::io, std::time;

const String FONT = "assets/fonts/NotoSansJP.ttf"; // from the repository root, where `c3ro run` is started
const int LIMIT = 3_000_000;

enum Kind {
	COUNT, // the button that starts a task
	BUMP, // the other button, which answers while tasks run
	TICK, // moves the bar while tasks run
	COUNTED, // a task's result
}

// The one message type of Primes: clicks, ticks and the results of its tasks.
struct PrimesMsg {
	Kind kind;
	int primes;
	long ms;
}

// Runs on a worker thread: slow on purpose, by trial division.
fn PrimesMsg count_primes(int limit) {
	Clock start = clock::now();
	int primes;
	for (int n = 2; n < limit; n++) {
		bool prime = true;
		for (int d = 2; d * d <= n; d++) {
			if (n % d == 0) {
				prime = false;
				break;
			}
		}
		if (prime) primes++;
	}
	return { COUNTED, primes, start.to_now().to_ms() };
}

struct Primes {
	int running; // tasks not finished yet
	PrimesMsg last; // the latest result
	int bumps;
	int phase; // where the bar is
	TimerId ticker;
	bool pooled; // tasks run on a pool of two workers
}

fn void Primes.update(&self, Cx* cx, PrimesMsg msg) {
	entity::Handle{Primes} me = entity::current(cx);
	switch (msg.kind) {
		case COUNT:
			if (catch me.spawn(cx, &count_primes, LIMIT)) break;
			if (!self.running++) self.ticker = me.send_every(cx, 30 * time::MS, (PrimesMsg) { .kind = TICK });
		case BUMP: self.bumps++;
		case TICK: self.phase = (self.phase + 1) % 40;
		case COUNTED:
			self.last = msg;
			if (!--self.running) cx.cancel_timer(self.ticker);
	}
	cx.notify();
}

const Style BUTTON = {
	.px = 16,
	.h = 40,
	.rounded = 8,
	.align = CENTER,
	.bg = { 0x45, 0x47, 0x5a, 255 },
	.hover = { .bg = { 0x58, 0x5b, 0x70, 255 } },
	.cursor = POINTER,
};

const Color LABEL = { 0xcd, 0xd6, 0xf4, 255 };

fn void Primes.render(&self, Cx* cx) {
	entity::Handle{Primes} me = entity::current(cx);
	cx.@div({ .flex = COLUMN, .gap = 20, .p = 32, .bg = cubeui::rgb(0x1e1e2e) }) {
		cx.@div({ .gap = 12 }) {
			cx.@div(BUTTON) {
				cx.on_click(me, (PrimesMsg) { .kind = COUNT });
				cx.text(string::tformat("Count primes below %d", LIMIT), { .color = LABEL });
			};
			cx.@div(BUTTON) {
				cx.on_click(me, (PrimesMsg) { .kind = BUMP });
				cx.text(string::tformat("Clicked %d times", self.bumps), { .color = LABEL });
			};
		};
		cx.@div({ .w = 400, .h = 8, .rounded = 4, .bg = cubeui::rgb(0x313244) }) {
			if (self.running) {
				cx.@div({ .w = self.phase * 8.0f }) {
				};
				cx.@div({ .w = 80, .h = 8, .rounded = 4, .bg = cubeui::rgb(0x89b4fa) }) {
				};
			}
		};
		String status = self.running ? string::tformat(
			"%d task(s) %s",
			self.running,
			self.pooled ? "on a pool of 2 workers" : "on threads of their own"
		)
			: self.last.kind == COUNTED ? string::tformat(
				"%d primes, counted in %d ms",
				self.last.primes,
				self.last.ms
			)
			: "Press the button; the window keeps answering while the count runs";
		cx.text(status, { .color = LABEL });
	};
}

fn int main(String[] args) {
	Window window;
	if (catch cubeui::open_window(&window, { .title = "tasks", .width = 640, .height = 220 })) return 1;
	defer window.close();

	App app;
	app.init(mem);
	defer app.free();
	if (catch app.load_font(FONT)) {
		io::eprintfn("cannot load %s; run `mise run fonts` first", FONT);
		return 1;
	}

	// `-- --pool` runs the tasks on two workers, so a third press waits for one; without it each press gets a thread
	bool pooled = args.len > 1 && args[1] == "--pool";
	if (pooled && @catch(app.start_task_pool(2))) return 1;

	entity::create{Primes}(&app, { .pooled = pooled });
	app.run(&window);
	return 0;
}
