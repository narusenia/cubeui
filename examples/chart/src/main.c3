module chart;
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

	Chart chart = {
		.title = "Visitors per month",
		.values = { 42, 48, 61, 58, 72, 90, 104, 98, 83, 70, 55, 63 },
	};
	if (catch app.open_window({ .title = "chart", .width = 640, .height = 400 }, chart)) return 1;
	app.run();
	return 0;
}
