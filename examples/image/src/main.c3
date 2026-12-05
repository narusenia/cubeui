module image_example;
import cubeui, std::io;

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
	App app;
	app.init(mem);
	defer app.free();
	Image? cube = app.load_image(CUBE);
	if (catch cube) {
		io::eprintfn("cannot load %s", CUBE);
		return 1;
	}

	entity::Handle{Pictures} root = entity::create(&app, (Pictures) { cube });
	if (catch app.open_window({ .title = "image", .width = 480, .height = 260 }, root)) return 1;
	app.follow_system_theme(); // LIGHT or DARK, as the system appearance asks
	app.run();
	return 0;
}
