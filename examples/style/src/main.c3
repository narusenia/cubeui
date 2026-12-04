module gallery;
import cubeui, cubeui::entity, cubeui_sdl3, std::io;

const String FONT = "assets/fonts/NotoSansJP.ttf"; // from the repository root, where `c3ro run` is started

fn int main() {
	cubeui_sdl3::Window window;
	if (catch cubeui_sdl3::open(&window, { .title = "style", .width = 720, .height = 640 })) return 1;
	defer window.close();

	App app;
	app.init(mem);
	defer app.free();
	if (catch app.load_font(FONT)) {
		io::eprintfn("cannot load %s; run `mise run fonts` first", FONT);
		return 1;
	}

	entity::create{Gallery}(&app, { });
	app.run(&window);
	return 0;
}
