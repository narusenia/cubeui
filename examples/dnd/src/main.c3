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

// A column cards are dropped on; it shows the accent while a card is over it.
fn Style lane(Theme* t) {
	return {
		.flex = COLUMN,
		.gap = t.space * 2,
		.p = t.space * 2,
		.w = 180,
		.h = 300,
		.rounded = t.radius,
		.bg = t.surface,
		.border = 1,
		.border_color = t.border,
		.drop_over = { .bg = t.background, .border_color = t.primary },
		.transition = transition::QUICK,
	};
}

fn Style card(Theme* t) {
	return {
		.px = t.space * 2,
		.py = t.space * 1.5f,
		.rounded = t.radius,
		.bg = t.background,
		.border = 1,
		.border_color = t.border,
		.hover = { .border_color = t.primary },
		.cursor = POINTER,
	};
}

const String FONT = "assets/fonts/NotoSansJP.ttf"; // from the repository root, where `c3ro run` is started

fn void Board.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	cx.@div(
		{ .flex = COLUMN, .gap = t.space * 4, .p = t.space * 4, .bg = t.background },
		cx.on_drop(&Board.drop_files)
	) {
		cx.@div({ .gap = t.space * 3, .align = START }) {
			foreach (column, name : COLUMNS) {
				cx.@div(lane(t), cx.on_drop(&Board.move, (int)column)) {
					cx.text(name, { .color = t.muted });
					foreach (i, c : self.cards) {
						if (c.column != column) continue;
						cx.@div({ ...card(t), .key = (ulong)i + 1 }, cx.drag((CardId) { (int)i })) {
							cx.text(c.title);
						};
					}
				};
			}
		};
		if (!self.files.len()) {
			cx.text("Drop files from Finder here", { .color = t.muted });
		}
		foreach (f : self.files) cx.text(f, { .color = t.muted, .ellipsis = true });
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
	entity::Handle{Board} root = entity::create(&app, board);
	if (catch app.open_window({ .title = "dnd", .width = 640, .height = 520 }, root)) return 1;
	app.follow_system_theme(); // LIGHT or DARK, as the system appearance asks
	app.run();
	return 0;
}
