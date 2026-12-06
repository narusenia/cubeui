module text_demo;
import qbui, std::io;

const String FONT = "assets/fonts/NotoSansJP.ttf"; // from the repository root, where `c3ro run` is started

struct Article {
	int unused;
}

fn void Article.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	cx.@div({ .flex = COLUMN, .p = t.space * 6, .gap = t.space * 3 }) {
		cx.text("qbui", { .font_size = t.font_size.md * 2, .color = t.primary });
		cx.text(
			"A GPU-accelerated UI library for C3. Text is shaped with HarfBuzz, rasterized into a glyph atlas by qbui's own rasterizer, and wrapped by its own line breaker."
		);
		cx.text(
			"日本語の文章も表示できます。行頭に「。」や「、」が来てしまうときは、その前の文字ごと次の行へ送ります（禁則処理）。ウィンドウの幅を変えると、折り返す位置が変わります。",
			{ .font_size = t.font_size.md * 1.25f }
		);
		cx.text(
			"Characters Noto Sans JP lacks come from an installed font: 한국어, ไทย, עברית",
			{ .color = t.muted }
		);
		cx.@div({ .w = 280 }) {
			cx.text("A line in a 280 px box that is cut with an ellipsis when it does not fit", { .ellipsis = true });
		};
		cx.@div({ .p = t.space * 2, .bg = t.primary, .rounded = t.radius.md }) {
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

	if (catch app.open_window({ .title = "text", .width = 640, .height = 480 }, (Article) { })) return 1;
	app.run();
	return 0;
}
