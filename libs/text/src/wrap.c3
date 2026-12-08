// Line breaking: greedy, breaking after spaces and between CJK characters, with Japanese
// line-breaking rules (kinsoku) for characters that may not start or end a line.
module text;
import std::collections::list;

<* One line of a wrapped text: bytes [start, end) of it, trailing spaces left out of `end` and `width`. *>
struct Line {
	sz start, end;
	float width;
}

<*
 Break `s`, set at `size` pixels, into lines no wider than `max_width` pixels where the text allows; '\n' always
 breaks. The returned array is allocated from `allocator`.
*>
fn Line[] Font.wrap(&self, String s, float size, float max_width, Allocator allocator) {
	@pool() {
		return wrap_widths(s, self.prefix_widths(s, size), max_width, allocator);
	};
}

<*
 Break `s` as `Font.wrap` does, with the running widths `prefix` of it (as `Font.prefix_widths` makes them), such as
 of text shaped in parts with several fonts. The returned array is allocated from `allocator`.
 @require prefix.len == s.len + 1
*>
fn Line[] wrap_widths(String s, float[] prefix, float max_width, Allocator allocator) {
	List{Line} lines;
	lines.init(allocator);

	@pool() {
		sz start = 0;
		sz brk = -1; // latest place a line may break, as a byte offset
		sz char_brk = -1; // latest place between two characters that does not split a mark from its letter
		Char32 prev = 0;

		for (sz p = 0; p < s.len;) {
			sz n = s.len - p;
			Char32 c = conv::utf8_to_char32(&s[p], &n) ?? 0xFFFD;
			if (n < 1) n = 1;

			if (c == '\n') {
				lines.push(line(s, prefix, start, p));
				start = p + n;
				brk = -1;
				prev = 0;
				p += n;
				continue;
			}

			if (p > start && can_break(prev, c) && !joins_previous(prev, c)) brk = p;
			if (p > start && !joins_previous(prev, c)) char_brk = p;
			if (!is_space(c) && prefix[p + n] - prefix[start] > max_width && p > start) {
				// a word longer than the line breaks between characters, keeping marks with their letter
				sz at = brk > start ? brk : char_brk > start ? char_brk : p;
				if (at != p || !joins_previous(prev, c)) {
					lines.push(line(s, prefix, start, at));
					start = at;
					brk = -1;
				}
			}

			prev = c;
			p += n;
		}
		lines.push(line(s, prefix, start, s.len));
	};

	return lines.array_view();
}

<*
 Running widths of `s` at `size` pixels: prefix[i] is the width of bytes [0, i), and a cluster's advance counts at
 its first byte. The array comes from the temp allocator, so call this inside `@pool`.
*>
fn float[] Font.prefix_widths(&self, String s, float size) {
	float[] prefix = mem::temp_array(float, s.len + 1);
	foreach (g : self.shape(s, size, tmem)) prefix[g.cluster + 1] += g.advance;
	for (sz i = 1; i <= s.len; i++) prefix[i] += prefix[i - 1];
	return prefix;
}

fn Line line(String s, float[] prefix, sz start, sz end) @private {
	while (end > start && s[end - 1] == ' ') end--;
	return { start, end, prefix[end] - prefix[start] };
}

fn bool can_break(Char32 before, Char32 after) @private {
	if (is_space(after)) return false;
	if (is_space(before)) return true;
	if (!is_cjk(before) && !is_cjk(after)) return false;
	return !no_break_before(after) && !no_break_after(before);
}

<*
 Whether `c` belongs to the same character as `before` on screen, so no line or cut may fall between them: a combining
 mark, a variation selector, a skin tone, or either side of a zero width joiner. A shortcut for grapheme clusters:
 Hangul jamo and other cluster rules of UAX #29 are not followed.
*>
fn bool joins_previous(Char32 before, Char32 c) {
	if (before == 0x200D || c == 0x200D) return true;
	return (c >= 0x0300 && c <= 0x036F) || (c >= 0x1AB0 && c <= 0x1AFF) || (c >= 0x1DC0 && c <= 0x1DFF)
		|| (c >= 0x20D0 && c <= 0x20FF)
		|| (c >= 0xFE00 && c <= 0xFE0F)
		|| (c >= 0xFE20 && c <= 0xFE2F)
		|| c == 0x3099
		|| c == 0x309A
		|| (c >= 0x1F3FB && c <= 0x1F3FF)
		|| (c >= 0xE0020 && c <= 0xE007F)
		|| (c >= 0xE0100 && c <= 0xE01EF);
}

fn bool is_space(Char32 c) @private => c == ' ' || c == '\t' || c == 0x3000;

// Han, kana, CJK punctuation and full-width forms.
fn bool is_cjk(Char32 c) @private {
	return (c >= 0x3000 && c <= 0x9FFF) || (c >= 0xF900 && c <= 0xFAFF) || (c >= 0xFF00 && c <= 0xFFEF);
}

// Kinsoku: closing punctuation, small kana and prolonged sound marks may not start a line.
fn bool no_break_before(Char32 c) @private {
	switch (c) {
		case '、':
		case '。':
		case '，':
		case '．':
		case '・':
		case '：':
		case '；':
		case '！':
		case '？':
		case '）':
		case '」':
		case '』':
		case '】':
		case '〕':
		case '〉':
		case '》':
		case '〟':
		case '’':
		case '”':
		case 'ー':
		case '々':
		case '〻':
		case 'ゝ':
		case 'ゞ':
		case 'ヽ':
		case 'ヾ':
		case 'ぁ':
		case 'ぃ':
		case 'ぅ':
		case 'ぇ':
		case 'ぉ':
		case 'っ':
		case 'ゃ':
		case 'ゅ':
		case 'ょ':
		case 'ゎ':
		case 'ァ':
		case 'ィ':
		case 'ゥ':
		case 'ェ':
		case 'ォ':
		case 'ッ':
		case 'ャ':
		case 'ュ':
		case 'ョ':
		case 'ヮ':
		case 'ヵ':
		case 'ヶ':
		case ')':
		case ']':
		case '}':
		case ',':
		case '.':
		case '!':
		case '?':
		case ':':
		case ';':
			return true;
		default:
			return false;
	}
}

// Kinsoku: opening brackets may not end a line.
fn bool no_break_after(Char32 c) @private {
	switch (c) {
		case '（':
		case '「':
		case '『':
		case '【':
		case '〔':
		case '〈':
		case '《':
		case '〝':
		case '‘':
		case '“':
		case '(':
		case '[':
		case '{':
			return true;
		default:
			return false;
	}
}
