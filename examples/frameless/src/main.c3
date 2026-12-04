module frameless;
import cubeui, cubeui::entity;

struct Frameless {
	int unused;
}

// No frame: the top bar moves the window, and the edges resize it.
fn void Frameless.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN, .bg = cubeui::rgb(0x1e1e2e), .border = 1, .border_color = cubeui::rgb(0x45475a) }) {
		cx.@div({ .h = 36, .bg = cubeui::rgb(0x313244), .drag = true }) {
		};
		cx.@div({ .grow = 1, .p = 24 }) {
			cx.@div({ .w = 120, .h = 80, .rounded = 12, .bg = cubeui::rgb(0xcba6f7) }) {
			};
		};
	};
}

fn int main() {
	Window window;
	if (catch cubeui::open_window(
		&window,
		{ .title = "frameless", .width = 480, .height = 320, .min_width = 240, .min_height = 160, .titlebar = NONE }
	)) return 1;
	defer window.close();

	App app;
	app.init(mem);
	defer app.free();

	entity::create{Frameless}(&app, { });
	app.run(&window);
	return 0;
}
