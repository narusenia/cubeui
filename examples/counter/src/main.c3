module counter;
import cubeui, cubeui::entity, cubeui_sdl3;

enum CounterMsg { INC, DEC }

struct Counter { int count; }

fn void Counter.update(&self, Cx* cx, CounterMsg msg)
{
	switch (msg)
	{
		case INC: self.count++;
		case DEC: if (self.count > 0) self.count--;
	}
	cx.notify();
}

const Style BUTTON = {
	.w = 48, .h = 48, .rounded = 12,
	.bg = { 0x45, 0x47, 0x5a, 255 },
	.hover = { .bg = { 0x58, 0x5b, 0x70, 255 } },
};

// No text yet: the count is the length of a bar.
fn void Counter.render(&self, Cx* cx)
{
	entity::Handle{Counter} me = entity::current(cx);
	cx.@div({ .flex = COLUMN, .gap = 24, .px = 40, .align = START, .bg = cubeui::rgb(0x1e1e2e) })
	{
		cx.@div({ .h = 40, .drag = true }) {}; // the transparent title bar, with the traffic lights in it
		cx.@div({ .gap = 12 })
		{
			cx.@div(BUTTON) { cx.on_click(me, CounterMsg.DEC); };
			cx.@div(BUTTON) { cx.on_click(me, CounterMsg.INC); };
		};
		cx.@div({ .w = 8 + self.count * 24.0f, .h = 24, .rounded = 6, .bg = cubeui::rgb(0x89b4fa) }) {};
	};
}

fn void main()
{
	cubeui_sdl3::Window window;
	if (catch cubeui_sdl3::open(&window, { .title = "counter", .width = 640, .height = 260, .titlebar = TRANSPARENT })) return;
	defer window.close();
	App app;
	app.init(mem);
	defer app.free();
	entity::create{Counter}(&app.entities, {});
	app.run(&window);
}
