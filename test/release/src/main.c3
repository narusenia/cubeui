// The smallest app, built as debug and as release; `mise run check:release` compares their symbols.
module release_check;
import cubeui, cubeui::entity;

struct View {
	int unused;
}

fn void View.render(&self, Cx* cx) {
	cx.@div({ }) {
	};
}

fn int main() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{View} root = entity::create(&app, (View) { });
	if (catch app.open_window({ .title = "release check" }, root)) return 1;
	app.run();
	return 0;
}
