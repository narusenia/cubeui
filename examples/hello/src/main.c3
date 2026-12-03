module hello;
import cubeui, cubeui::entity, cubeui_sdl3;

struct Hello { int unused; }

fn void Hello.render(&self, Cx* cx)
{
	cx.@div({ .bg = cubeui::rgb(0x1e1e2e) }) {};
}

fn void main()
{
	cubeui_sdl3::Window window;
	if (catch cubeui_sdl3::open(&window, "hello", 640, 400)) return;
	defer window.close();
	App app;
	app.init(mem);
	defer app.free();
	entity::create{Hello}(&app.entities, {});
	app.run(&window);
}
