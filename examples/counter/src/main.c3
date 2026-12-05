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

// A square button in the theme's colors.
fn Style button(Theme* t) {
	return {
		.w = t.space * 10,
		.h = t.space * 10,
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

const String FONT = "assets/fonts/NotoSansJP.ttf"; // from the repository root, where `c3ro run` is started

fn void Counter.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	cx.@div({ .flex = COLUMN, .gap = t.space * 4, .px = t.space * 8, .align = START, .bg = t.background }) {
		cx.box({ .h = 40, .drag = true }); // the transparent title bar; the traffic lights are centered in it
		cx.@div({ .gap = t.space * 2 }) {
			cx.@div(button(t), cx.on_click(&Counter.dec)) {
				cx.text("−", { .font_size = t.font_size * 1.5f });
			};
			cx.@div({ .w = t.space * 16, .align = CENTER, .justify = CENTER }) {
				cx.textf({ .font_size = t.font_size * 2 }, "%d", self.count);
			};
			cx.@div(button(t), cx.on_click(&Counter.inc)) {
				cx.text("+", { .font_size = t.font_size * 1.5f });
			};
		};
		// the bar moves to its new width over 200 ms whenever the count changes
		float w = cx.tween(t.space * 2 + self.count * t.space * 4, cubeui::ms(200));
		cx.box({ .w = w, .h = t.space * 4, .rounded = t.radius, .bg = t.primary });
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

	entity::Handle{Counter} root = entity::create(&app, (Counter) { });
	if (catch app.open_window(
		{ .title = "counter", .width = 640, .height = 260, .titlebar = TRANSPARENT, .traffic_lights = { 16, 13 } },
		root
	)) return 1;
	app.follow_system_theme(); // LIGHT or DARK, as the system appearance asks
	app.run();
	return 0;
}
