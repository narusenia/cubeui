module anim;
import cubeui, std::io;

const String FONT = "assets/fonts/NotoSansJP.ttf"; // from the repository root, where `c3ro run` is started
const int MAX_ITEMS = 6;
const float TRACK = 300;
const float DOT = 24;

// A row of the list: it grows in when added and shrinks out when removed, so it keeps its tween as a field.
struct Item {
	int id;
	anim::Tween{float} life;
	bool leaving;
}

// Each button runs a method of Demo; render reads the panel and the dot with cx.tween and cx.spring, which need no
// fields, and the rows' tweens with cx.animate.
struct Demo {
	bool open;
	bool right;
	Timeline pulse;
	uint[3] dots; // parts of `pulse`
	Item[MAX_ITEMS] items;
	int count;
	int next_id;
	bool dark;
}

fn void Demo.toggle_panel(&self, Cx* cx) => self.open = !self.open;

fn void Demo.move_dot(&self, Cx* cx, bool right) => self.right = right;

fn void Demo.add(&self, Cx* cx) {
	self.prune(cx);
	if (self.count == MAX_ITEMS) return;
	Item* item = &self.items[self.count++];
	*item = { .id = ++self.next_id };
	item.life.to(cx, 1f, cubeui::ms(250));
}

fn void Demo.remove(&self, Cx* cx) {
	for (int i = self.count - 1; i >= 0; i--) {
		if (self.items[i].leaving) continue;
		self.items[i].leaving = true;
		self.items[i].life.to(cx, 0f, cubeui::ms(250), ease::IN_CUBIC);
		return;
	}
}

// The first row goes last; rows keyed by id slide to their new places.
fn void Demo.shuffle(&self, Cx* cx) {
	if (self.count < 2) return;
	Item first = self.items[0];
	for (int i = 1; i < self.count; i++) self.items[i - 1] = self.items[i];
	self.items[self.count - 1] = first;
}

fn void Demo.toggle_theme(&self, Cx* cx) {
	self.dark = !self.dark;
	cx.app.set_theme(self.dark ? cubeui::DARK : cubeui::LIGHT);
}

// Drop the rows whose exit has ended.
fn void Demo.prune(&self, Cx* cx) {
	int kept = 0;
	for (int i = 0; i < self.count; i++) {
		if (self.items[i].leaving && !self.items[i].life.running(cx.app.time)) continue;
		self.items[kept++] = self.items[i];
	}
	self.count = kept;
}

// A button that runs a method of Demo, with its argument if it takes one, when clicked.
macro void button(Cx* cx, String label, ...) {
	Theme* t = cx.theme();
	cx.@div(
		{
			.px = 12,
			.h = 32,
			.align = CENTER,
			.rounded = t.radius,
			.bg = t.surface,
			.border = 1,
			.border_color = t.border,
			.hover = { .bg = t.primary, .border_color = t.primary },
			.transition = transition::QUICK,
			.cursor = POINTER,
		},
		cx.on_click(...$vaarg)
	) {
		cx.text(label, { .nowrap = true });
	};
}

fn void Demo.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	cx.@div({ .flex = COLUMN, .gap = 16, .p = 24, .align = START, .bg = t.background, .color = t.text }) {
		cx.@div({ .flex = COLUMN }) {
			cx.@div({ .gap = 8 }) {
				button(cx, "open / close", &Demo.toggle_panel);
				button(cx, self.dark ? "light" : "dark", &Demo.toggle_theme);
			};
			// a tween: the room for the panel, its gap included, so nothing jumps when it is gone
			float open = cx.tween(self.open ? 1f : 0f, cubeui::ms(300));
			cx.@div({ .flex = COLUMN, .justify = END, .h = 80 * open }) {
				if (open > 0) {
					cx.@div(
						{
							.w = 320,
							.h = 64 * open,
							.fade = 1 - open,
							.px = 12,
							.align = CENTER,
							.bg = t.surface,
							.rounded = t.radius
						}
					) {
						cx.text("A panel that opens with a tween", { .nowrap = true });
					};
				}
			};
		};

		cx.@div({ .gap = 8, .align = CENTER }) {
			button(cx, "◀", &Demo.move_dot, false);
			cx.@div({ .w = TRACK, .h = DOT, .rounded = DOT / 2, .bg = t.surface, .align = CENTER }) {
				// a spring: overshoots, then settles
				float x = cx.spring(self.right ? TRACK - DOT : 0f);
				cx.box({ .w = DOT, .h = DOT, .rounded = DOT / 2, .bg = t.primary, .x = x });
			};
			button(cx, "▶", &Demo.move_dot, true);
		};

		cx.@div({ .gap = 8, .h = 24, .align = CENTER }) {
			foreach (part : self.dots) {
				float p = cx.timeline(&self.pulse, part); // a timeline: staggered, back and forth, forever
				cx.box({ .w = 12, .h = 12, .rounded = 6, .bg = t.primary, .fade = 0.8f * (1 - p) });
			}
		};

		cx.@div({ .gap = 8 }) {
			button(cx, "add", &Demo.add);
			button(cx, "remove", &Demo.remove);
			button(cx, "shuffle", &Demo.shuffle);
		};
		cx.@div({ .flex = COLUMN, .w = 320 }) {
			for (int i = 0; i < self.count; i++) {
				Item* item = &self.items[i];
				float life = cx.animate(&item.life);
				if (life <= 0) continue;
				cx.@div(
					{
						.h = 32 * life,
						.fade = 1 - life,
						.px = 12,
						.align = CENTER,
						.key = (ulong)item.id,
						.transition = { ...transition::SMOOTH, .layout = true }, // slides when shuffled
						.bg = i % 2 ? t.background : t.surface,
					}
				) {
					cx.textf({ .nowrap = true }, "item %d", item.id);
				};
			}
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
	app.follow_system_theme();

	Demo demo = { .pulse = { .repeat = cubeui::FOREVER, .alternate = true } };
	demo.dots[0] = demo.pulse.then(cubeui::ms(400), ease::IN_OUT_SINE);
	for (int i = 1; i < 3; i++) {
		demo.pulse.wait(cubeui::ms(150));
		demo.dots[i] = demo.pulse.with(cubeui::ms(400), ease::IN_OUT_SINE);
	}
	demo.pulse.play(&app);
	entity::Handle{Demo} root = entity::create(&app, demo);
	if (catch app.open_window({ .title = "anim", .width = 480, .height = 560 }, root)) return 1;
	root.get(&app)!!.dark = app.platform.dark(); // the toggle starts on the system appearance
	app.run();
	return 0;
}
