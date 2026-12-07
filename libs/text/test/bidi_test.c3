module text::bidi_test @test;
import text;

// Hebrew letters are two bytes each: א at 4, ב at 6, ג at 8 in "abc אבג def".
fn void a_hebrew_word_in_latin_reads_right_to_left_in_place() {
	@pool() {
		BidiRun[] runs = text::bidi_runs("abc אבג def", tmem);
		test::@check(runs.len == 3);
		test::@check(runs[0].start == 0 && runs[0].end == 4 && !runs[0].rtl());
		test::@check(runs[1].start == 4 && runs[1].end == 10 && runs[1].rtl());
		test::@check(runs[2].start == 10 && runs[2].end == 14 && !runs[2].rtl());
	};
}

fn void a_hebrew_line_puts_latin_and_trailing_punctuation_to_the_left() {
	@pool() {
		// logical: שלום (0..8), space (8), abc (9..12), ! (12)
		BidiRun[] runs = text::bidi_runs("שלום abc!", tmem);
		test::@check(runs.len == 3);
		test::@check(runs[0].start == 12 && runs[0].end == 13 && runs[0].rtl(), "the ! ends the line, at its left");
		test::@check(runs[1].start == 9 && runs[1].end == 12 && !runs[1].rtl());
		test::@check(runs[2].start == 0 && runs[2].end == 9 && runs[2].rtl(), "the space goes with the Hebrew");
	};
}

fn void numbers_in_hebrew_keep_their_digits_left_to_right() {
	@pool() {
		// logical: אב (0..4), space, 123 (5..8), space, גד (9..13)
		BidiRun[] runs = text::bidi_runs("אב 123 גד", tmem);
		test::@check(runs.len == 3);
		test::@check(runs[0].start == 8 && runs[0].end == 13 && runs[0].rtl());
		test::@check(runs[1].start == 5 && runs[1].end == 8 && runs[1].level == 2);
		test::@check(runs[2].start == 0 && runs[2].end == 5 && runs[2].rtl());
	};
}

fn void latin_alone_is_one_run() {
	@pool() {
		test::@check(!text::has_rtl("plain text, 123"));
		BidiRun[] runs = text::bidi_runs("plain text, 123", tmem);
		test::@check(runs.len == 1 && runs[0].level == 0);
	};
}

fn void every_engine_shapes_mixed_lines_in_visual_order() {
	foreach (engine : (Engine[]) { HARFBUZZ, text::DEFAULT_ENGINE }) {
		Font f;
		f.load(mem, "../../test/fonts/NotoSansJP.ttf", engine: engine)!!;
		defer f.free();

		@pool() {
			uint[] expected = { 0, 1, 2, 3, 8, 6, 4, 10, 11, 12, 13 };
			Glyph[] glyphs = f.shape("abc אבג def", 16, tmem);
			test::@check(glyphs.len == expected.len, "%s: %d glyphs", engine, glyphs.len);
			foreach (i, g : glyphs) test::@check(
				g.cluster == expected[i],
				"%s: glyph %d has cluster %d",
				engine,
				i,
				g.cluster
			);
		};
	}
}

fn void a_byte_order_mark_keeps_a_latin_line_left_to_right() {
	@pool() {
		BidiRun[] runs = text::bidi_runs("﻿hello!", tmem);
		test::@check(runs.len == 1 && runs[0].level == 0);
	};
}
