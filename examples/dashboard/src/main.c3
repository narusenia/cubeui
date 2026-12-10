module dashboard;
import qbui;

fn int main() {
	App app;
	app.init(mem);
	defer app.free();
	if (catch app.open_window({ .title = "dashboard", .width = 960, .height = 760 }, new_dashboard(&app))) return 1;
	app.run();
	return 0;
}
