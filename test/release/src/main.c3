// The smallest app, built as debug and as release; `mise run check:release` compares their symbols.
module release_check;
import cubeui, cubeui::entity, cubeui_sdl3;

struct View {
	int unused;
}

fn void View.render(&self, Cx* cx) {
	cx.@div({ }) {
	};
}

fn int main() {
	cubeui_sdl3::Window window;
	if (catch cubeui_sdl3::open(&window, { .title = "release check" })) return 1;
	defer window.close();

	App app;
	app.init(mem);
	defer app.free();
	entity::create{View}(&app, { });
	app.run(&window);
	return 0;
}
