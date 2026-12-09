module markdown_code_link_test @test;
import markdown, markdown_test;

fn void a_link_after_a_code_span_holding_a_link_close_still_parses() {
	markdown::Document d = markdown::parse("[a `](x)` b](url) and [c](d)\n");
	defer d.free();
	markdown::Inline* p = &d.blocks[0].content;
	@pool() {
		String spans = markdown_test::spans_of(p);
		test::@check(spans.contains("LINK:c"), "spans: %s", spans);
		test::@check(spans.contains("LINK:a ](x) b"), "spans: %s", spans);
	};
}
