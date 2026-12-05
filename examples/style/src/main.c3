module gallery;
import cubeui;

fn int main() {
	App app;
	app.init(mem);
	defer app.free();
	if (catch app.open_window({ .title = "style", .width = 720, .height = 640 }, (Gallery) { })) return 1;
	app.run();
	return 0;
}
