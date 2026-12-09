module qbui::kit::markdown_view_test;
import qbui, markdown;

// Shows a document, with a copy button on each code block that notes the block it copies.
struct Reply {
	markdown::Document doc;
	sz copied;
}

fn void Reply.copy(&self, Cx* cx, sz block) => self.copied = block;

fn void Reply.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN, .align = START }) {
		cx.@div({ .flex = COLUMN, .w = 400 }) {
			kit::@markdown(cx, &self.doc ; sz block) {
				kit::icon_button(cx, qbui::icon(Lucide.COPY), cx.on_click(&Reply.copy, block));
			};
		};
	};
}

fn void Reply.free(&self) => self.doc.free();

module qbui::kit::markdown_view_test @test;
import qbui, qbui::entity, markdown, std::collections::list;

const String NOTO = "../../test/fonts/NotoSansJP.ttf";

fn void overlapping_spans_become_sorted_runs_apart() {
	markdown::Document d = markdown::parse("a **b [c](u) d** e");
	defer d.free();
	Theme t = qbui::LIGHT;
	@pool() {
		TextRun[] runs = kit::markdown_runs(&d.blocks[0].content, &&(kit::MarkdownLook) { }, &t);
		test::@check(qbui::is_sorted(runs));
		test::eq(runs.len, 3); // "b ", "c" (strong and link), " d"
		test::@check(runs[1].underline && runs[1].color == t.primary);
		test::@check(!runs[0].underline && runs[0].color == t.text);
	};
}

fn void each_kind_of_block_is_drawn_and_a_streamed_fence_shows_as_code() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	Reply reply = {
		.doc = markdown::parse(
			"# Plan\n\n- [x] parse\n- draw\n\n> later\n\n| a | b |\n|---|---|\n| 1 | 2 |\n\n```c3\nfn void main()"
		)
	};
	entity::Handle{Reply} h = entity::create(&app, reply);
	app.set_root(h);
	app.step();
	foreach (String text : { "Plan", "parse", "draw", "later", "a", "2", "c3", "fn void main()" }) {
		test::@check(qbui::find_text(app.root_tree(), text) != null, "%s is drawn", text);
	}

	app.click_element(qbui::find_text(app.root_tree(), "c3").next); // the copy button of the open code block
	test::eq(h.get(&app)!!.copied, (sz)5); // the sixth block

	h.get(&app)!!.doc.append(" {\n}\n```\n\nDone.");
	h.notify(&app);
	app.step();
	test::@check(qbui::find_text(app.root_tree(), "fn void main() {\n}") != null);
	test::@check(qbui::find_text(app.root_tree(), "Done.") != null);
}

fn void the_cells_of_a_column_line_up_from_row_to_row() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	Reply reply = {
		.doc = markdown::parse("| Part | Where |\n|---|--:|\n| Parser | libs/markdown |\n| View | kit |\n")
	};
	entity::Handle{Reply} h = entity::create(&app, reply);
	app.set_root(h);
	app.step();
	Element* header = qbui::find_text(app.root_tree(), "Where").parent;
	Element* wide = qbui::find_text(app.root_tree(), "libs/markdown").parent;
	Element* narrow = qbui::find_text(app.root_tree(), "kit").parent;
	test::eq(header.rect.x, wide.rect.x);
	test::eq(header.rect.w, narrow.rect.w);
	Element* kit = qbui::find_text(app.root_tree(), "kit");
	Element* libs = qbui::find_text(app.root_tree(), "libs/markdown");
	test::eq(kit.rect.x + kit.rect.w, libs.rect.x + libs.rect.w); // right-aligned
}
