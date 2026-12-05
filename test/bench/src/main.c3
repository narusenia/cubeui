// Frame time of a long list of text, rendered headless: each step of a frame timed on its own.
module bench;
import cubeui, cubeui::entity, cubeui_macos, std::io, std::time, std::collections::list;

const int ROWS = 1000;
const int FRAMES = 100;
const uint WIDTH = 800;
const uint HEIGHT = 600;
const float SCALE = 2;
const double TARGET_MS = 8; // CPU time of a frame: render, layout and quads

struct Rows {
	Scroll scroll;
}

fn void Rows.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	cx.@div({ .flex = COLUMN, .bg = t.background }) {
		cx.@div({ .flex = COLUMN, .grow = 1, .gap = 4, .p = 8, .scroll = &self.scroll }) {
			for (int i = 0; i < ROWS; i++) {
				cx.@div({ .p = 6, .rounded = 4, .bg = t.surface }) {
					cx.text(
						string::tformat("row %d: the quick brown fox jumps over the lazy dog", i),
						{ .color = t.text }
					);
				};
			}
		};
	};
}

fn int main() {
	Headless target;
	if (catch cubeui_macos::open_headless(&target, WIDTH, HEIGHT, SCALE)) return 1;
	defer target.close();
	App app;
	app.init(mem);
	defer app.free();
	if (catch app.load_font("assets/fonts/NotoSansJP.ttf")) {
		io::eprintn("cannot load the font; run `mise run fonts` first");
		return 1;
	}
	entity::Handle{Rows} rows = entity::create(&app, { });

	NanoDuration[4] total;
	sz quads;
	for (int frame = 0; frame < FRAMES; frame++) {
		(void)rows.notify(&app);
		Clock start = clock::now();
		app.frame();
		NanoDuration render = start.to_now();
		@pool() {
			Element* root = app.root_tree();
			Clock layout_start = clock::now();
			cubeui::layout(root, WIDTH, HEIGHT, tmem, &app.fonts);
			NanoDuration layout = layout_start.to_now();
			Clock draw_start = clock::now();
			List{Quad} list;
			list.tinit();
			cubeui::draw_list(root, &list, null, &app.fonts, SCALE);
			NanoDuration draw = draw_start.to_now();
			Clock gpu_start = clock::now();
			(void)target.render(root.style.bg, list.array_view(), tmem, &app.fonts.atlas);
			NanoDuration gpu = gpu_start.to_now();
			if (frame > 0) {
				// the first frame rasterizes the glyphs
				total[0] += render;
				total[1] += layout;
				total[2] += draw;
				total[3] += gpu;
			}
			quads = list.len();
		};
	}

	double n = FRAMES - 1;
	io::printfn("frame, %d rows of text, %d quads, mean of %d frames:", ROWS, quads, FRAMES - 1);
	io::printfn("  render  %6.2f ms", total[0].to_sec() * 1000 / n);
	io::printfn("  layout  %6.2f ms", total[1].to_sec() * 1000 / n);
	io::printfn("  quads   %6.2f ms", total[2].to_sec() * 1000 / n);
	io::printfn("  gpu     %6.2f ms (headless, with the read back)", total[3].to_sec() * 1000 / n);
	double cpu = (total[0] + total[1] + total[2]).to_sec() * 1000 / n;
	if (cpu > TARGET_MS) {
		io::eprintfn("MISSED: frame CPU time %.2f ms, target %.0f ms", cpu, TARGET_MS);
		return 1;
	}
	return 0;
}
