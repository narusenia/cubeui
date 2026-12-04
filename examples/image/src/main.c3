module image_example;
import cubeui, cubeui::entity, cubeui_sdl3, std::io;

// from the repository root, where `c3ro run` is started
const String CUBE = "examples/image/assets/cube.png";

struct Pictures {
	Image cube;
}

fn void Pictures.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	cx.@div({ .bg = t.background, .p = t.space * 4, .gap = t.space * 4, .align = END }) {
		cx.image(self.cube);
		cx.image(self.cube, { .w = 96 });
		cx.image(self.cube, { .h = 48 });
	};
}

fn int main() {
	cubeui_sdl3::Window window;
	if (catch cubeui_sdl3::open(&window, { .title = "image", .width = 480, .height = 260 })) return 1;
	defer window.close();

	App app;
	app.init(mem);
	defer app.free();
	Image? cube = app.load_image(CUBE);
	if (catch cube) {
		io::eprintfn("cannot load %s", CUBE);
		return 1;
	}

	entity::create{Pictures}(&app, { cube });
	app.run(&window);
	return 0;
}
