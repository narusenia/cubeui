// Frame time of a long list of text, rendered headless, each step of a frame timed on its own: 1000 rows all rendered,
// then 100 000 rows in a uniform list scrolled on every frame.
module bench;
import qbui, qbui::entity, qbui_macos, std::io, std::time, std::collections::list;

const int ROWS = 1000;
const int LIST_ROWS = 100_000;
const float LIST_ROW_HEIGHT = 24;
const int FRAMES = 100;
const uint WIDTH = 800;
const uint HEIGHT = 600;
const float SCALE = 2;
const double TARGET_MS = 8; // CPU time of a frame: render, layout and quads

struct Rows {
	Scroll scroll;
	bool uniform; // the uniform list of LIST_ROWS rows instead of ROWS rows
}

fn void Rows.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	cx.@div({ .flex = COLUMN, .bg = t.background }) {
		if (self.uniform) {
			cx.@uniform_list(&self.scroll, LIST_ROWS, LIST_ROW_HEIGHT, { .grow = 1, .px = 8 } ; sz row) {
				cx.text(
					string::tformat("line %d: the quick brown fox jumps over the lazy dog", row),
					{ .color = t.text, .nowrap = true }
				);
			};
			return;
		}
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

// Renders FRAMES frames of `rows` and prints the mean time of each step; false when the CPU time misses its target.
fn bool measure(App* app, Headless* target, entity::Handle{Rows} rows, String name) {
	NanoDuration[4] total;
	sz quads;
	for (int frame = 0; frame < FRAMES; frame++) {
		Rows* r = rows.get(app)!!;
		if (r.uniform) r.scroll.y = frame * 997f; // a new part of the list on every frame
		(void)rows.notify(app);
		Clock start = clock::now();
		app.frame();
		NanoDuration render = start.to_now();
		@pool() {
			Element* root = app.root_tree();
			Clock layout_start = clock::now();
			qbui::layout(root, WIDTH, HEIGHT, tmem, &app.fonts);
			NanoDuration layout = layout_start.to_now();
			Clock draw_start = clock::now();
			List{Quad} list;
			list.tinit();
			qbui::draw_list(root, &list, null, &app.fonts, SCALE);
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
	io::printfn("frame, %s, %d quads, mean of %d frames:", name, quads, FRAMES - 1);
	io::printfn("  render  %6.2f ms", total[0].to_sec() * 1000 / n);
	io::printfn("  layout  %6.2f ms", total[1].to_sec() * 1000 / n);
	io::printfn("  quads   %6.2f ms", total[2].to_sec() * 1000 / n);
	io::printfn("  gpu     %6.2f ms (headless, with the read back)", total[3].to_sec() * 1000 / n);
	double cpu = (total[0] + total[1] + total[2]).to_sec() * 1000 / n;
	if (cpu > TARGET_MS) {
		io::eprintfn("MISSED: frame CPU time of %s %.2f ms, target %.0f ms", name, cpu, TARGET_MS);
		return false;
	}
	return true;
}

fn int main() {
	Headless target;
	if (catch qbui_macos::open_headless(&target, WIDTH, HEIGHT, SCALE)) return 1;
	defer target.close();
	App app;
	app.init(mem);
	defer app.free();
	if (catch app.load_font("assets/fonts/NotoSansJP.ttf")) {
		io::eprintn("cannot load the font; run `mise run fonts` first");
		return 1;
	}

	bool met = measure(&app, &target, entity::create(&app, (Rows) { }), string::tformat("%d rows of text", ROWS));
	entity::Handle{Rows} list = entity::create(&app, (Rows) { .uniform = true });
	app.set_root(list);
	met = measure(&app, &target, list, string::tformat("%d rows in a scrolled uniform list", LIST_ROWS)) && met;
	return met ? 0 : 1;
}
