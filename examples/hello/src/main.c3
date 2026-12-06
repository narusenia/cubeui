module hello;
import qbui;

const Style CARD = { .w = 160, .h = 100 }; // splatted into each card's style, which adds its own fields

struct Hello {
	int unused;
}

fn void Hello.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	cx.@div({ .flex = COLUMN, .p = t.space * 8, .gap = t.space * 4, .align = START }) {
		cx.text("hello, qbui", { .font_size = t.font_size.md * 2 });
		cx.@div({ .gap = t.space * 4 }) {
			cx.box({ ...CARD, .bg = t.primary, .rounded = t.radius.md });
			cx.box({ ...CARD, .bg = t.surface, .rounded = t.radius.md, .border = 1, .border_color = t.border });
			cx.box(
				{
					...CARD,
					.bg = t.surface,
					.rounded = t.radius.md,
					.shadow = { .y = 4, .blur = 12, .color = { 0, 0, 0, 40 } }
				}
			);
		};
	};
}

fn int main() {
	App app;
	app.init(mem);
	defer app.free();
	if (catch app.open_window({ .title = "hello", .width = 640, .height = 400 }, (Hello) { })) return 1;
	app.run();
	return 0;
}
