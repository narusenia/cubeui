module tasks;
import cubeui, std::io, std::time;

const String FONT = "assets/fonts/NotoSansJP.ttf"; // from the repository root, where `c3ro run` is started
const int LIMIT = 3_000_000;

enum Kind {
	TICK, // moves the bar while tasks run
	COUNTED, // a task's result
}

// The message type of Primes: ticks of its timer and the results of its tasks. Its buttons run methods.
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

// Start a task, and the timer that moves the bar while tasks run.
fn void Primes.count(&self, Cx* cx) {
	entity::Handle{Primes} me = entity::current(cx);
	if (catch me.spawn(cx, &count_primes, LIMIT)) return;
	if (!self.running++) self.ticker = me.send_every(cx, cubeui::ms(30), (PrimesMsg) { .kind = TICK });
}

fn void Primes.bump(&self, Cx* cx) => self.bumps++;

fn void Primes.update(&self, Cx* cx, PrimesMsg msg) {
	switch (msg.kind) {
		case TICK: self.phase = (self.phase + 1) % 40;
		case COUNTED:
			self.last = msg;
			if (!--self.running) cx.cancel_timer(self.ticker);
	}
}

fn Style button(Theme* t) {
	return {
		.px = t.space * 3,
		.h = t.space * 7,
		.rounded = t.radius,
		.align = CENTER,
		.bg = t.surface,
		.border = 1,
		.border_color = t.border,
		.hover = { .bg = t.border },
		.pressed = { .bg = t.background },
		.cursor = POINTER,
	};
}

fn void Primes.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	cx.@div({ .flex = COLUMN, .gap = t.space * 4, .p = t.space * 6, .bg = t.background }) {
		cx.@div({ .gap = t.space * 2 }) {
			cx.@div(button(t), cx.on_click(&Primes.count)) {
				cx.textf({ }, "Count primes below %d", LIMIT);
			};
			cx.@div(button(t), cx.on_click(&Primes.bump)) {
				cx.textf({ }, "Clicked %d times", self.bumps);
			};
		};
		cx.@div({ .w = 400, .h = 8, .rounded = t.radius, .bg = t.border }) {
			if (self.running) {
				cx.box({ .w = 80, .h = 8, .rounded = t.radius, .x = self.phase * 8.0f, .bg = t.primary });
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
		cx.text(status, { .color = t.muted });
	};
}

fn int main(String[] args) {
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

	entity::Handle{Primes} root = entity::create(&app, (Primes) { .pooled = pooled });
	if (catch app.open_window({ .title = "tasks", .width = 640, .height = 220 }, root)) return 1;
	app.follow_system_theme(); // LIGHT or DARK, as the system appearance asks
	app.run();
	return 0;
}
