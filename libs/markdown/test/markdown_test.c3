module markdown_test;
import markdown, std::collections::list;

const String SAMPLE = "# Title\n"
	"\n"
	"A *first* paragraph with **bold**, `code`, a [link](https://example.com)\n"
	"and ~~old~~ text that goes on.\n"
	"\n"
	"- one\n"
	"- two\n"
	"  continued\n"
	"  - nested\n"
	"1. first\n"
	"2) second\n"
	"- [ ] open task\n"
	"- [x] done task\n"
	"\n"
	"> quoted\n"
	"lazily\n"
	"\n"
	"```c3\n"
	"fn void main() {\n"
	"}\n"
	"```\n"
	"\n"
	"| Name | Size |\n"
	"|:-----|-----:|\n"
	"| a | 1 |\n"
	"| b \\| c |\n"
	"\n"
	"---\n";

// The spans of an inline as "KIND:text" joined by spaces, for comparing.
fn String spans_of(markdown::Inline* text) {
	DString out;
	out.tinit();
	foreach (s : text.spans) {
		if (out.len()) out.append(" ");
		out.appendf("%s:%s", s.kind, text.text[s.start:s.end - s.start]);
	}
	return out.str_view();
}

// The blocks of a document as "KIND level text" lines, with spans, for comparing two parses.
fn String outline(markdown::Document* d) {
	DString out;
	out.tinit();
	foreach (&b : d.blocks) {
		out.appendf("%s %d %s %s|", b.kind, b.level, b.content.text, spans_of(&b.content));
		foreach (&c : b.cells) out.appendf("[%s]", c.text);
	}
	return out.str_view();
}

module markdown_test @test;
import markdown, std::collections::list;

fn void blocks_of_each_kind_are_read() {
	markdown::Document d = markdown::parse(SAMPLE);
	defer d.free();
	markdown::BlockKind[*] kinds = {
		HEADING, PARAGRAPH, ITEM, ITEM, ITEM, ITEM, ITEM, ITEM, ITEM, QUOTE, CODE, TABLE, RULE
	};
	test::eq(d.blocks.len(), kinds.len);
	foreach (i, kind : kinds) test::eq(d.blocks[i].kind, kind);

	test::eq(d.blocks[0].level, 1);
	test::eq(d.blocks[0].content.text, "Title");
	test::eq(d.blocks[3].content.text, "two continued");
	test::eq(d.blocks[4].level, 1); // nested
	test::@check(d.blocks[5].ordered && d.blocks[5].number == 1 && d.blocks[6].number == 2);
	test::eq(d.blocks[7].task, markdown::TaskMark.OPEN);
	test::eq(d.blocks[8].task, markdown::TaskMark.DONE);
	test::eq(d.blocks[8].content.text, "done task");
	test::eq(d.blocks[9].content.text, "quoted lazily");
	test::eq(d.blocks[10].lang, "c3");
	test::eq(d.blocks[10].content.text, "fn void main() {\n}");
	test::@check(!d.blocks[10].open);

	markdown::Block* table = &d.blocks[11];
	test::eq(table.columns, 2);
	test::eq(table.cells.len(), 6);
	test::eq(table.aligns[0], markdown::Align.LEFT);
	test::eq(table.aligns[1], markdown::Align.RIGHT);
	test::eq(table.cells[4].text, "b | c");
	test::eq(table.cells[5].text, ""); // a missing cell
}

fn void inline_markup_becomes_spans_over_the_plain_text() {
	markdown::Document d = markdown::parse(SAMPLE);
	defer d.free();
	markdown::Inline* p = &d.blocks[1].content;
	test::eq(p.text, "A first paragraph with bold, code, a link and old text that goes on.");
	@pool() {
		test::eq(spans_of(p), "EMPHASIS:first STRONG:bold CODE:code LINK:link STRIKE:old");
	};
	foreach (s : p.spans) {
		if (s.kind == LINK) test::eq(s.url, "https://example.com");
	}
}

fn void nested_unpaired_and_escaped_markers() {
	markdown::Document d = markdown::parse("***both*** and **[a *b*](u)** 2 * 3 \\*no\\* `a `` b` x_y_z");
	defer d.free();
	markdown::Inline* p = &d.blocks[0].content;
	test::eq(p.text, "both and a b 2 * 3 *no* a `` b x_y_z");
	@pool() {
		test::eq(spans_of(p), "STRONG:both EMPHASIS:both EMPHASIS:b LINK:a b STRONG:a b CODE:a `` b");
	};
}

fn void an_unclosed_fence_is_code_to_the_end() {
	markdown::Document d = markdown::parse("text\n\n```\nlet x = 1\n");
	defer d.free();
	test::eq(d.blocks[1].kind, markdown::BlockKind.CODE);
	test::@check(d.blocks[1].open);
	test::eq(d.blocks[1].content.text, "let x = 1");
}

fn void appending_a_few_characters_at_a_time_gives_the_same_blocks_and_parses_only_the_last() {
	markdown::Document whole = markdown::parse(SAMPLE);
	defer whole.free();
	markdown::Document streamed = markdown::document();
	defer streamed.free();
	for (sz i = 0; i < SAMPLE.len; i += 3) streamed.append(SAMPLE[i:i + 3 <= SAMPLE.len ? 3 : SAMPLE.len - i]);
	@pool() {
		test::eq(outline(&streamed), outline(&whole));
	};
	// each append parses the last block again, and the ones it starts: far fewer than every block every time
	test::@check(streamed.parsed < SAMPLE.len / 3 * 3, "%d blocks parsed", streamed.parsed);
	ulong before = streamed.parsed;
	streamed.append("\nmore");
	test::eq(streamed.parsed - before, (ulong)2); // the rule again, and the new paragraph
}
