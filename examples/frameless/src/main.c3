module frameless;
import cubeui;

struct Frameless {
	int unused;
}

// No frame: the top bar moves the window, and the edges resize it.
fn void Frameless.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	cx.@div({ .flex = COLUMN, .bg = t.background, .border = 1, .border_color = t.border }) {
		cx.box({ .h = t.space * 8, .bg = t.surface, .border = 1, .border_color = t.border, .drag = true });
		cx.@div({ .grow = 1, .p = t.space * 4 }) {
			cx.box({ .w = 120, .h = 80, .rounded = t.radius, .bg = t.primary });
		};
	};
}

fn int main() {
	App app;
	app.init(mem);
	defer app.free();

	entity::Handle{Frameless} root = entity::create(&app, (Frameless) { });
	if (catch app.open_window(
		{ .title = "frameless", .width = 480, .height = 320, .min_width = 240, .min_height = 160, .titlebar = NONE },
		root
	)) return 1;
	app.follow_system_theme(); // LIGHT or DARK, as the system appearance asks
	app.run();
	return 0;
}
