module text_demo;
import cubeui, cubeui::entity, std::io;

const String FONT = "assets/fonts/NotoSansJP.ttf"; // from the repository root, where `c3ro run` is started

struct Article {
	int unused;
}

fn void Article.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN, .bg = cubeui::rgb(0xfafafa), .p = 32, .gap = 16 }) {
		cx.text("cubeui", { .font_size = 32, .color = cubeui::rgb(0x1e66f5) });
		cx.text(
			"A GPU-accelerated UI library for C3. Text is shaped with HarfBuzz, rasterized into a glyph atlas by cubeui's own rasterizer, and wrapped by its own line breaker."
		);
		cx.text(
			"日本語の文章も表示できます。行頭に「。」や「、」が来てしまうときは、その前の文字ごと次の行へ送ります（禁則処理）。ウィンドウの幅を変えると、折り返す位置が変わります。",
			{ .font_size = 18 }
		);
		cx.text(
			"Characters Noto Sans JP lacks come from an installed font: 한국어, ไทย, עברית",
			{ .font_size = 14 }
		);
		cx.@div({ .w = 280 }) {
			cx.text("A line in a 280 px box that is cut with an ellipsis when it does not fit", { .ellipsis = true });
		};
		cx.@div({ .p = 12, .bg = cubeui::rgb(0x313244), .rounded = 8 }) {
			cx.text(
				"Light text in a dark box: 暗い箱の中の文字",
				{ .color = cubeui::rgb(0xcdd6f4), .font_size = 14 }
			);
		};
	};
}

fn int main() {
	Window window;
	if (catch cubeui::open_window(&window, { .title = "text", .width = 640, .height = 480 })) return 1;
	defer window.close();

	App app;
	app.init(mem);
	defer app.free();
	if (catch app.load_font(FONT)) {
		io::eprintfn("cannot load %s; run `mise run fonts` first", FONT);
		return 1;
	}

	entity::create{Article}(&app, { });
	app.run(&window);
	return 0;
}
