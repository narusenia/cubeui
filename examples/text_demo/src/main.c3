module text_demo;
import cubeui, std::io;

const String FONT = "assets/fonts/NotoSansJP.ttf"; // from the repository root, where `c3ro run` is started

struct Article {
	int unused;
}

fn void Article.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	cx.@div({ .flex = COLUMN, .bg = t.background, .p = t.space * 6, .gap = t.space * 3 }) {
		cx.text("cubeui", { .font_size = t.font_size * 2, .color = t.primary });
		cx.text(
			"A GPU-accelerated UI library for C3. Text is shaped with HarfBuzz, rasterized into a glyph atlas by cubeui's own rasterizer, and wrapped by its own line breaker."
		);
		cx.text(
			"日本語の文章も表示できます。行頭に「。」や「、」が来てしまうときは、その前の文字ごと次の行へ送ります（禁則処理）。ウィンドウの幅を変えると、折り返す位置が変わります。",
			{ .font_size = t.font_size * 1.25f }
		);
		cx.text(
			"Characters Noto Sans JP lacks come from an installed font: 한국어, ไทย, עברית",
			{ .color = t.muted }
		);
		cx.@div({ .w = 280 }) {
			cx.text("A line in a 280 px box that is cut with an ellipsis when it does not fit", { .ellipsis = true });
		};
		cx.@div({ .p = t.space * 2, .bg = t.primary, .rounded = t.radius }) {
			cx.text("Text on the accent: アクセント色の箱の中の文字", { .color = t.on_primary });
		};
	};
}

fn int main() {
	App app;
	app.init(mem);
	defer app.free();
	if (catch app.load_font(FONT)) {
		io::eprintfn("cannot load %s; run `mise run fonts` first", FONT);
		return 1;
	}

	entity::Handle{Article} root = entity::create(&app, (Article) { });
	if (catch app.open_window({ .title = "text", .width = 640, .height = 480 }, root)) return 1;
	app.follow_system_theme(); // LIGHT or DARK, as the system appearance asks
	app.run();
	return 0;
}
