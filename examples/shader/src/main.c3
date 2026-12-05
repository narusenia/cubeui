module shader;
import cubeui, shader::shaders;

fn int main() {
	App app;
	app.init(mem);
	defer app.free();
	Waves waves = { app.shader(shaders::GRADIENT) };
	if (catch app.open_window({ .title = "shader", .width = 480, .height = 320 }, waves)) return 1;
	app.run();
	return 0;
}
