module gallery;
import cubeui, std::io;

const String FONT = "assets/fonts/NotoSansJP.ttf"; // from the repository root, where `c3ro run` is started

fn int main() {
	App app;
	app.init(mem);
	defer app.free();
	if (catch app.load_font(FONT)) {
		io::eprintfn("cannot load %s; run `mise run fonts` first", FONT);
		return 1;
	}

	if (catch app.open_window({ .title = "style", .width = 720, .height = 640 }, (Gallery) { })) return 1;
	app.run();
	return 0;
}
