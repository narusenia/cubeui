module hello;
import cubeui, cubeui::entity, cubeui_sdl3;

struct Hello {
	int unused;
}

fn void Hello.render(&self, Cx* cx) {
	cx.@div({ .bg = cubeui::rgb(0x1e1e2e), .p = 40, .gap = 24, .align = START }) {
		cx.@div({ .w = 160, .h = 100, .bg = cubeui::rgb(0x89b4fa), .rounded = 16 }) {
		};
		cx.@div(
			{
				.w = 160,
				.h = 100,
				.bg = cubeui::rgb(0x313244),
				.rounded = 8,
				.border = 3,
				.border_color = cubeui::rgb(0xf38ba8)
			}
		) {
		};
		cx.@div(
			{
				.w = 160,
				.h = 100,
				.bg = cubeui::rgb(0xa6e3a1),
				.rounded = 24,
				.shadow = { .y = 8, .blur = 16, .color = { 0, 0, 0, 160 } }
			}
		) {
		};
	};
}

fn void main() {
	cubeui_sdl3::Window window;
	if (catch cubeui_sdl3::open(&window, { .title = "hello", .width = 640, .height = 400 })) return;
	defer window.close();

	App app;
	app.init(mem);
	defer app.free();

	entity::create{Hello}(&app.entities, { });
	app.run(&window);
}
