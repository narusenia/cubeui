module text::layout_test @test;
import text, std::math;

const String NOTO = "../../test/fonts/NotoSansJP.ttf";

macro void @with_layout(String s, float max_width; @body(Layout* l)) {
	Font f;
	f.load(mem, NOTO)!!;
	defer f.free();
	Layout l = f.layout(s, 16, max_width, 20, mem);
	defer l.free();

	@body(&l);
}

fn void every_boundary_maps_to_its_place_and_back_on_wrapped_latin() {
	String s = "hello world foo bar";
	@with_layout(s, 60 ; Layout* l) {
		test::ge(l.lines.len, 2);
		foreach (line : l.lines) {
			for (sz at = line.start; at <= line.end; at++) {
				float[<2>] p = l.position_of(at);
				if (at < line.end || at == s.len) test::eq(l.offset_at(p.x, p.y + 10), at);
			}
		}
	};
}

fn void wrapped_japanese_maps_whole_characters() {
	String s = "日本語は文字の間で折り返す。";
	@with_layout(s, 50 ; Layout* l) {
		test::ge(l.lines.len, 3);
		for (sz at = 0; at <= s.len; at += 3) {
			float[<2>] p = l.position_of(at);
			sz line = l.line_of(at);
			test::eq(p.y, line * 20f);
			if (at < l.lines[line].end || at == s.len) test::eq(l.offset_at(p.x + 1, p.y + 1), at);
		}
		// a point inside a character snaps to one of its ends
		test::eq(l.offset_at(5, 5) % 3, 0);
	};
}

fn void points_outside_the_text_land_on_its_edges() {
	String s = "one\ntwo";
	@with_layout(s, float::inf ; Layout* l) {
		test::eq(l.lines.len, 2);
		test::eq(l.offset_at(-10, -10), 0);
		test::eq(l.offset_at(1000, 5), 3); // before the '\n'
		test::eq(l.offset_at(1000, 1000), s.len);
		test::eq(l.line_of(4), 1);
		TextBox caret = l.caret_rect(4, 2);
		test::eq(caret.x, 0f);
		test::eq(caret.y, 20f);
		test::eq(caret.h, 20f);
		test::eq(l.line_box(0).w, l.position_of(3).x);
	};
}

fn void a_point_past_a_letter_and_its_mark_lands_after_both() {
	@with_layout("é", 1000 ; Layout* l) {
		test::eq(l.offset_at(100, 5), 3);
	};
}
