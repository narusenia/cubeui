module anim;
import cubeui, cubeui::entity, std::io, std::time;

const String FONT = "assets/fonts/NotoSansJP.ttf"; // from the repository root, where `c3ro run` is started
const int MAX_ITEMS = 6;
const float TRACK = 300;
const float DOT = 24;

enum AnimMsg {
	PANEL,
	LEFT,
	RIGHT,
	ADD,
	REMOVE,
	SHUFFLE,
	THEME,
}

// A row of the list: it grows in when added and shrinks out when removed.
struct Item {
	int id;
	anim::Tween{float} life;
	bool leaving;
}

struct Demo {
	bool open;
	anim::Tween{float} panel;
	anim::Spring{float} dot;
	Timeline pulse;
	uint[3] dots; // parts of `pulse`
	Item[MAX_ITEMS] items;
	int count;
	int next_id;
	bool dark;
}

fn void Demo.update(&self, Cx* cx, AnimMsg msg) {
	switch (msg) {
		case PANEL:
			self.open = !self.open;
			self.panel.to(cx, self.open ? 1f : 0f, 300 * time::MS);
		case LEFT: self.dot.to(cx, 0f);
		case RIGHT: self.dot.to(cx, TRACK - DOT);
		case ADD:
			self.prune(cx);
			if (self.count == MAX_ITEMS) break;
			Item* item = &self.items[self.count++];
			*item = { .id = ++self.next_id };
			item.life.to(cx, 1f, 250 * time::MS);
		case REMOVE:
			for (int i = self.count - 1; i >= 0; i--) {
				if (self.items[i].leaving) continue;
				self.items[i].leaving = true;
				self.items[i].life.to(cx, 0f, 250 * time::MS, ease::IN_CUBIC);
				break;
			}
		case SHUFFLE:
			// the first row goes last; rows keyed by id slide to their new places
			if (self.count < 2) break;
			Item first = self.items[0];
			for (int i = 1; i < self.count; i++) self.items[i - 1] = self.items[i];
			self.items[self.count - 1] = first;
		case THEME:
			self.dark = !self.dark;
			cx.app.set_theme(self.dark ? cubeui::DARK : cubeui::LIGHT);
	}
	cx.notify();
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

fn void button(Cx* cx, entity::Handle{Demo} me, String label, AnimMsg msg) {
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
			.transition = { .duration = 150 * time::MS, .ease = ease::OUT_QUAD },
			.cursor = POINTER,
		}
	) {
		cx.on_click(me, msg);
		cx.text(label, { .nowrap = true });
	};
}

fn void Demo.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	entity::Handle{Demo} me = entity::current(cx);
	cx.@div({ .flex = COLUMN, .gap = 16, .p = 24, .align = START, .bg = t.background, .color = t.text }) {
		cx.@div({ .flex = COLUMN }) {
			cx.@div({ .gap = 8 }) {
				button(cx, me, "open / close", PANEL);
				button(cx, me, self.dark ? "light" : "dark", THEME);
			};
			// a tween: the room for the panel, its gap included, so nothing jumps when it is gone
			float open = cx.animate(&self.panel);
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
			button(cx, me, "◀", LEFT);
			cx.@div({ .w = TRACK, .h = DOT, .rounded = DOT / 2, .bg = t.surface, .align = CENTER }) {
				Style dot = { .w = DOT, .h = DOT, .rounded = DOT / 2, .bg = t.primary, .overlay = true };
				dot.mx = cx.animate(&self.dot); // a spring: overshoots, then settles
				cx.@div(dot) {
				};
			};
			button(cx, me, "▶", RIGHT);
		};

		cx.@div({ .gap = 8, .h = 24, .align = CENTER }) {
			foreach (part : self.dots) {
				float p = cx.timeline(&self.pulse, part); // a timeline: staggered, back and forth, forever
				cx.@div({ .w = 12, .h = 12, .rounded = 6, .bg = t.primary, .fade = 0.8f * (1 - p) }) {
				};
			}
		};

		cx.@div({ .gap = 8 }) {
			button(cx, me, "add", ADD);
			button(cx, me, "remove", REMOVE);
			button(cx, me, "shuffle", SHUFFLE);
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
						.transition = {
							.duration = 200 * time::MS,
							.ease = ease::OUT_CUBIC,
							.layout = true
						}, // slides when shuffled
						.bg = i % 2 ? t.background : t.surface,
					}
				) {
					cx.text(string::tformat("item %d", item.id), { .nowrap = true });
				};
			}
		};
	};
}

fn int main() {
	Window window;
	if (catch cubeui::open_window(&window, { .title = "anim", .width = 480, .height = 560 })) return 1;
	defer window.close();

	App app;
	app.init(mem);
	defer app.free();
	if (catch app.load_font(FONT)) {
		io::eprintfn("cannot load %s; run `mise run fonts` first", FONT);
		return 1;
	}
	app.follow_system_theme();

	Demo demo = { .pulse = { .repeat = cubeui::FOREVER, .alternate = true }, .dark = window.dark() };
	demo.dots[0] = demo.pulse.then(400 * time::MS, ease::IN_OUT_SINE);
	for (int i = 1; i < 3; i++) {
		demo.pulse.wait(150 * time::MS);
		demo.dots[i] = demo.pulse.with(400 * time::MS, ease::IN_OUT_SINE);
	}
	demo.pulse.play(&app);
	entity::create{Demo}(&app, demo);
	app.run(&window);
	return 0;
}
