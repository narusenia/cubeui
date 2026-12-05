module dnd;
import cubeui, std::io, std::collections::list;

// What a dragged card carries; columns take values of this type.
struct CardId {
	int index;
}

struct Card {
	String title;
	int column;
}

struct Board {
	Card[6] cards;
	List{String} files; // the paths of the last files dropped, newest first
}

const String[3] COLUMNS = { "To do", "Doing", "Done" };
const int MAX_FILES = 5;

fn void Board.move(&self, Cx* cx, int column, CardId card) => self.cards[card.index].column = column;

fn void Board.drop_files(&self, Cx* cx, Paths dropped) {
	foreach (path : dropped.paths) {
		self.files.insert_at(0, path.copy(mem));
		if (self.files.len() > MAX_FILES) self.files.pop()!!.free(mem);
	}
}

fn void Board.free(&self) {
	foreach (f : self.files) f.free(mem);
	self.files.free();
}

const Color BACKGROUND = { 0x1e, 0x1e, 0x2e, 255 };
const Color LABEL = { 0xcd, 0xd6, 0xf4, 255 };
const Color MUTED = { 0x93, 0x99, 0xb2, 255 };

const Style LANE = {
	.flex = COLUMN,
	.gap = 8,
	.p = 12,
	.w = 180,
	.h = 300,
	.rounded = 12,
	.bg = { 0x31, 0x32, 0x44, 255 },
	.border = 2,
	.border_color = { 0x31, 0x32, 0x44, 255 },
	.drop_over = { .bg = { 0x45, 0x47, 0x5a, 255 }, .border_color = { 0x89, 0xb4, 0xfa, 255 } },
	.transition = transition::QUICK,
};

const Style CARD = {
	.px = 12,
	.py = 10,
	.rounded = 8,
	.bg = { 0x58, 0x5b, 0x70, 255 },
	.hover = { .bg = { 0x6c, 0x70, 0x86, 255 } },
	.cursor = POINTER,
};

const String FONT = "assets/fonts/NotoSansJP.ttf"; // from the repository root, where `c3ro run` is started

fn void Board.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN, .gap = 20, .p = 24, .bg = BACKGROUND, .color = LABEL }, cx.on_drop(&Board.drop_files)) {
		cx.@div({ .gap = 16, .align = START }) {
			foreach (column, name : COLUMNS) {
				cx.@div(LANE, cx.on_drop(&Board.move, (int)column)) {
					cx.text(name, { .color = MUTED, .font_size = 14 });
					foreach (i, card : self.cards) {
						if (card.column != column) continue;
						cx.@div({ ...CARD, .key = (ulong)i + 1 }, cx.drag((CardId) { (int)i })) {
							cx.text(card.title);
						};
					}
				};
			}
		};
		if (!self.files.len()) {
			cx.text("Drop files from Finder here", { .color = MUTED });
		}
		foreach (f : self.files) cx.text(f, { .color = MUTED, .ellipsis = true, .font_size = 14 });
	};
}

fn int main() {
	Window window;
	if (catch cubeui::open_window(&window, { .title = "dnd", .width = 640, .height = 520 })) return 1;
	defer window.close();

	App app;
	app.init(mem);
	defer app.free();
	if (catch app.load_font(FONT)) {
		io::eprintfn("cannot load %s; run `mise run fonts` first", FONT);
		return 1;
	}

	Board board = {
		.cards = {
			{ "Write the plan", 0 },
			{ "Draw the icons", 0 },
			{ "Measure start-up", 0 },
			{ "Element handlers", 1 },
			{ "Drag and drop", 1 },
			{ "Release v0.3", 2 },
		},
	};
	board.files.init(mem);
	entity::create{Board}(&app, board);
	app.run(&window);
	return 0;
}
