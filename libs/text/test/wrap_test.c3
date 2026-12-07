module text::wrap_test @test;
import text;

const String NOTO = "../../test/fonts/NotoSansJP.ttf";

// The lines of `s` wrapped at 16 px into `max_width`, as strings.
macro String[] wrap(Font* f, String s, float max_width) {
	Line[] lines = f.wrap(s, 16, max_width, tmem);
	String[] out = mem::temp_array(String, lines.len);
	foreach (i, l : lines) out[i] = s[l.start:l.end - l.start];
	return out;
}

macro void @with_font(; @body(Font* f)) {
	Font f;
	f.load(mem, NOTO)!!;
	defer f.free();

	@pool() {
		@body(&f);
	};
}

fn void latin_breaks_after_spaces_and_drops_them() {
	@with_font(; Font* f) {
		float w = f.width("hello world", 16);
		String[] l = wrap(f, "hello world foo", w + 1);
		test::@check(l.len == 2 && l[0] == "hello world" && l[1] == "foo", "%s", l);
		test::@check(wrap(f, "hello world foo", 1000).len == 1);
	};
}

fn void a_word_longer_than_the_line_breaks_between_characters() {
	@with_font(; Font* f) {
		float w = f.width("abcd", 16);
		String[] l = wrap(f, "abcdefghij kl", w + 1);
		test::@check(l.len >= 3 && l[0] == "abcd", "%s", l);
		foreach (line : f.wrap("abcdefghij kl", 16, w + 1, tmem)) test::@check(line.width <= w + 1);
	};
}

fn void every_line_keeps_at_least_one_character() {
	@with_font(; Font* f) {
		test::@check(wrap(f, "abc", 0).len == 3);
	};
}

fn void a_break_between_characters_keeps_marks_with_their_letter() {
	@with_font(; Font* f) {
		String[] l = wrap(f, "e\u0301e\u0301", 0);
		test::@check(l.len == 2 && l[0] == "e\u0301" && l[1] == "e\u0301", "%s", l);
		test::@check(
			text::joins_previous(
				'a',
				0x200D
			) && text::joins_previous(0x200D, 0x1F466) && !text::joins_previous('a', 'b')
		);
	};
}

fn void japanese_breaks_between_any_characters() {
	@with_font(; Font* f) {
		String[] l = wrap(f, "日本語の文章です", 16 * 3 + 1); // three characters per line
		test::@check(l.len == 3 && l[0] == "日本語" && l[1] == "の文章" && l[2] == "です", "%s", l);
	};
}

fn void closing_punctuation_and_small_kana_never_start_a_line() {
	@with_font(; Font* f) {
		String[] l = wrap(f, "あいう。えお", 16 * 3 + 1);
		test::@check(l[0] == "あい" && l[1] == "う。え" && l[2] == "お", "%s", l);

		l = wrap(f, "あいっえお", 16 * 2 + 1);
		test::@check(l[0] == "あ" && l[1] == "いっ", "%s", l);
	};
}

fn void opening_brackets_never_end_a_line() {
	@with_font(; Font* f) {
		String[] l = wrap(f, "あい「うえ」", 16 * 3 + 1);
		test::@check(l[0] == "あい" && l[1] == "「う" && l[2] == "え」", "%s", l);
	};
}

fn void newlines_always_break() {
	@with_font(; Font* f) {
		String[] l = wrap(f, "a\nb\n", 1000);
		test::@check(l.len == 3 && l[0] == "a" && l[1] == "b" && l[2] == "", "%s", l);
	};
}

fn void widths_leave_trailing_spaces_out() {
	@with_font(; Font* f) {
		Line[] l = f.wrap("日本 ", 16, 1000, tmem);
		test::@check(l[0].width == 32, "%f", l[0].width);
	};
}

fn void a_mark_after_a_japanese_letter_stays_with_it_on_overflow() {
	@with_font(; Font* f) {
		float w = f.width("ああか", 16) + 2;
		String[] l = wrap(f, "ああが。", w);
		test::@check(l.len == 2 && l[1] != "゙。", "%s", l);
	};
}
