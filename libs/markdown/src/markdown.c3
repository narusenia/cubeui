// Markdown parsed into blocks of plain text with spans for emphasis, code and links, for drawing as styled text. Text
// can be appended while it streams in: only the last block, the one the new text can still change, is parsed again.
module markdown;
import std::collections::list;

<* What a span of inline text is. *>
enum SpanKind {
	STRONG, // **text** or __text__
	EMPHASIS, // *text* or _text_
	CODE, // `text`
	LINK, // [text](url)
	STRIKE, // ~~text~~
}

<* Part of an Inline's text marked one way, in bytes of the text; spans can nest and overlap. *>
struct Span {
	SpanKind kind;
	sz start, end;
	String url; // LINK; owned by the document
}

<* Text with its markup taken out, and the spans the markup made. *>
struct Inline {
	String text; // owned by the document
	List{Span} spans; // in the order they close
}

<* What a block is. *>
enum BlockKind {
	PARAGRAPH,
	HEADING,
	CODE, // a fenced code block
	QUOTE,
	ITEM, // one item of a list
	TABLE,
	RULE, // a thematic break: ---, *** or ___
}

<* Whether a list item is a task, and whether it is done. *>
enum TaskMark {
	NONE,
	OPEN, // - [ ]
	DONE, // - [x]
}

<* How a table's column aligns its cells. *>
enum Align {
	NONE,
	LEFT,
	CENTER,
	RIGHT,
}

<* One block of a document. *>
struct Block {
	BlockKind kind;
	sz source_start; // where it starts in the document's source, in bytes
	int level; // HEADING: 1 to 6; ITEM: how deeply it is nested, from 0
	bool ordered; // ITEM: numbered rather than bulleted
	int number; // ITEM, when ordered
	TaskMark task; // ITEM
	String lang; // CODE: the word after the fence, such as "c3"; owned
	bool open; // CODE: the closing fence has not come yet
	Inline content; // every kind but TABLE and RULE; CODE has the code, without spans
	List{Inline} cells; // TABLE: row by row, `columns` to a row, the header row first
	List{Align} aligns; // TABLE: one for each column
	int columns; // TABLE
}

<*
 A Markdown document: its source and the blocks parsed from it. Make one with `parse` or `document`, add streamed
 text with `append`, and free it with `free`. Supports ATX headings, paragraphs, fenced code, block quotes, bulleted,
 numbered and task lists (nested by indentation), tables with alignment, thematic breaks, and inline strong,
 emphasis, code, links, strikethrough and backslash escapes.
*>
struct Document {
	Allocator allocator;
	DString source;
	List{Block} blocks;
	ulong parsed; // blocks parsed since it was made, to show that appending parses only the last ones
}

<* An empty document whose memory comes from `allocator`. *>
fn Document document(Allocator allocator = mem) {
	Document d = { .allocator = allocator };
	d.source.init(allocator);
	d.blocks.init(allocator);
	return d;
}

<* A document of `text`. *>
fn Document parse(String text, Allocator allocator = mem) {
	Document d = document(allocator);
	d.append(text);
	return d;
}

<* Free the source and the blocks. *>
fn void Document.free(&self) {
	foreach (&b : self.blocks) free_block(self, b);
	self.blocks.free();
	self.source.free();
}

<* Empty the document, as for a new message. *>
fn void Document.clear(&self) {
	foreach (&b : self.blocks) free_block(self, b);
	self.blocks.clear();
	self.source.clear();
}

<*
 Add `text` at the end of the source, as a streamed reply arrives, and parse again from the start of the last block,
 the only one the new text can change; the blocks before it stay as they were.
*>
fn void Document.append(&self, String text) {
	sz from = 0;
	if (self.blocks.len()) {
		Block last = self.blocks.pop()!!;
		from = last.source_start;
		free_block(self, &last);
	}
	self.source.append(text);
	parse_from(self, from);
}

fn void free_inline(Document* self, Inline* text) @private {
	text.text.free(self.allocator);
	foreach (s : text.spans) if (s.kind == LINK) s.url.free(self.allocator);
	text.spans.free();
}

fn void free_block(Document* self, Block* b) @private {
	free_inline(self, &b.content);
	foreach (&c : b.cells) free_inline(self, c);
	b.cells.free();
	b.aligns.free();
	b.lang.free(self.allocator);
}

// The block being read: its fields, and its raw text until it ends.
struct Building @private {
	bool active;
	Block block;
	DString raw;
	char fence_char; // CODE
	sz fence_len; // CODE
}

fn bool is_blank(String line) @private => !line.trim().len;

fn sz indent_of(String line) @private {
	sz n = 0;
	foreach (c : line) {
		if (c == ' ') {
			n++;
		} else if (c == '\t') {
			n += 4;
		} else {
			break;
		}
	}
	return n;
}

// The length of a run of `c` at the start of `s`.
fn sz run_of(String s, char c) @private {
	sz n = 0;
	while (n < s.len && s[n] == c) n++;
	return n;
}

fn void start(Document* self, Building* b, BlockKind kind, sz at) @private {
	*b = { .active = true, .block = { .kind = kind, .source_start = at } };
	b.raw.init(self.allocator);
}

fn void add_line(Building* b, String text, String joiner) @private {
	if (b.raw.len()) b.raw.append(joiner);
	b.raw.append(text);
}

// End the block being read: parse its inline text and add it to the document.
fn void finish(Document* self, Building* b) @private {
	if (!b.active) return;
	b.active = false;
	Block block = b.block;
	if (block.kind == CODE) {
		block.content = { .text = b.raw.copy_str(self.allocator) };
	} else {
		block.content = parse_inline(self, b.raw.str_view()); // empty for a table or a rule
	}
	b.raw.free();
	self.blocks.push(block);
	self.parsed++;
}

fn void parse_from(Document* self, sz from) @private {
	String src = self.source.str_view();
	Building b;
	sz at = from;
	while (at < src.len) {
		sz end = at;
		while (end < src.len && src[end] != '\n') end++;
		String line = src[at:end - at].trim_right("\r");
		sz next = end < src.len ? end + 1 : end;
		read_line(self, &b, src, line, at, &next);
		at = next;
	}
	finish(self, &b);
}

// Read one line into the block being read, or end it and start another. `next` is where the following line starts;
// a table's header moves it past the delimiter row.
fn void read_line(Document* self, Building* b, String src, String line, sz at, sz* next) @private {
	if (b.active && b.block.kind == CODE) {
		String t = line.trim_left();
		if (run_of(t, b.fence_char) >= b.fence_len && is_blank(t[run_of(t, b.fence_char)..])) {
			b.block.open = false;
			finish(self, b);
		} else {
			add_line(b, line, "\n");
		}
		return;
	}
	if (is_blank(line)) {
		finish(self, b);
		return;
	}
	sz indent = indent_of(line);
	String t = line.trim_left();

	// a fence
	char fc = t[0];
	if ((fc == '`' || fc == '~') && run_of(t, fc) >= 3) {
		finish(self, b);
		start(self, b, CODE, at);
		b.fence_char = fc;
		b.fence_len = run_of(t, fc);
		b.block.lang = t[b.fence_len..].trim().copy(self.allocator);
		b.block.open = true;
		return;
	}
	// a heading
	sz hashes = run_of(t, '#');
	if (hashes >= 1 && hashes <= 6 && (hashes == t.len || t[hashes] == ' ')) {
		finish(self, b);
		start(self, b, HEADING, at);
		b.block.level = (int)hashes;
		add_line(b, t[hashes..].trim().trim_right("#").trim(), "");
		finish(self, b);
		return;
	}
	// a thematic break
	if (is_rule(t)) {
		finish(self, b);
		start(self, b, RULE, at);
		finish(self, b);
		return;
	}
	// a quote
	if (fc == '>') {
		String rest = t[1..].trim_left(" ");
		if (!b.active || b.block.kind != QUOTE) {
			finish(self, b);
			start(self, b, QUOTE, at);
		}
		add_line(b, rest, " ");
		return;
	}
	// a list item
	if (try marker = list_marker(t)) {
		finish(self, b);
		start(self, b, ITEM, at);
		b.block.level = (int)(indent / 2);
		b.block.ordered = marker.ordered;
		b.block.number = marker.number;
		String rest = t[marker.len..];
		if (rest.starts_with("[ ] ")) {
			b.block.task = OPEN;
			rest = rest[4..];
		} else if (rest.starts_with("[x] ") || rest.starts_with("[X] ")) {
			b.block.task = DONE;
			rest = rest[4..];
		}
		add_line(b, rest, "");
		return;
	}
	// a table: a row of cells, then a row of dashes under the header
	if (fc == '|') {
		if (b.active && b.block.kind == TABLE) {
			add_row(self, &b.block, t);
			return;
		}
		String delimiter = line_at(src, *next);
		if (is_delimiter_row(delimiter.trim())) {
			finish(self, b);
			start(self, b, TABLE, at);
			b.block.cells.init(self.allocator);
			b.block.aligns.init(self.allocator);
			read_aligns(&b.block, delimiter.trim());
			add_row(self, &b.block, t);
			*next = next_line(src, *next);
			return;
		}
	}
	// a line that goes on the block being read
	if (b.active) {
		switch (b.block.kind) {
			case PARAGRAPH:
			case QUOTE: // a lazy continuation
				add_line(b, t, " ");
				return;
			case ITEM:
				if (indent >= 2) {
					add_line(b, t, " ");
					return;
				}
			default:
		}
	}
	finish(self, b);
	start(self, b, PARAGRAPH, at);
	add_line(b, t, "");
	return;
}

fn String line_at(String src, sz at) @private {
	if (at >= src.len) return "";
	sz end = at;
	while (end < src.len && src[end] != '\n') end++;
	return src[at:end - at].trim_right("\r");
}

fn sz next_line(String src, sz at) @private {
	while (at < src.len && src[at] != '\n') at++;
	return at < src.len ? at + 1 : at;
}

fn bool is_rule(String t) @private {
	char c = t[0];
	if (c != '-' && c != '*' && c != '_') return false;
	int count = 0;
	foreach (ch : t) {
		if (ch == c) {
			count++;
		} else if (ch != ' ' && ch != '\t') {
			return false;
		}
	}
	return count >= 3;
}

struct Marker @private {
	sz len; // the marker and the space after it
	bool ordered;
	int number;
}

faultdef NO_MARKER;

fn Marker? list_marker(String t) @private {
	if (t.len >= 2 && (t[0] == '-' || t[0] == '*' || t[0] == '+') && t[1] == ' ') return { .len = 2 };
	sz digits = 0;
	while (digits < t.len && digits < 9 && t[digits].is_digit()) digits++;
	if (digits && digits + 1 < t.len && (t[digits] == '.' || t[digits] == ')') && t[digits + 1] == ' ') {
		return { .len = digits + 2, .ordered = true, .number = t[:digits].to_int()!! };
	}
	return NO_MARKER~;
}

// The cells of a row such as "| a | b |", without the outer pipes; a pipe after a backslash stays in its cell.
fn void split_cells(String row, List{String}* out) @private {
	row = row.trim();
	if (row.starts_with("|")) row = row[1..];
	if (row.len && row[row.len - 1] == '|' && (row.len < 2 || row[row.len - 2] != '\\')) row = row[:row.len - 1];
	sz begin = 0;
	for (sz i = 0; i < row.len; i++) {
		if (row[i] == '\\') {
			i++;
			continue;
		}
		if (row[i] != '|') continue;
		out.push(row[begin:i - begin].trim());
		begin = i + 1;
	}
	out.push(row[begin..].trim());
}

fn bool is_delimiter_row(String row) @private {
	if (!row.starts_with("|") && !row.starts_with(":") && !row.starts_with("-")) return false;
	bool dash = false;
	foreach (c : row) {
		if (c == '-') {
			dash = true;
		} else if (c != '|' && c != ':' && c != ' ' && c != '\t') {
			return false;
		}
	}
	return dash;
}

fn void read_aligns(Block* table, String row) @private {
	@pool() {
		List{String} cells;
		cells.tinit();
		split_cells(row, &cells);
		foreach (c : cells) {
			bool left = c.starts_with(":");
			bool right = c.len && c[c.len - 1] == ':';
			table.aligns.push(left && right ? Align.CENTER : left ? Align.LEFT : right ? Align.RIGHT : Align.NONE);
		}
		table.columns = (int)cells.len();
	};
}

// Add a row of cells, as many as the header has: missing ones are empty and extra ones are left out.
fn void add_row(Document* self, Block* table, String row) @private {
	@pool() {
		List{String} cells;
		cells.tinit();
		split_cells(row, &cells);
		for (int i = 0; i < table.columns; i++) {
			table.cells.push(parse_inline(self, i < cells.len() ? cells[i] : ""));
		}
	};
}

// Inline parsing: the text is cut into tokens, runs of emphasis markers are paired, and the text is written out
// without the markers that paired, with a span for each pair.

enum TokenKind @private {
	TEXT,
	DELIMITER, // a run of *, _ or ~
	CODE,
	LINK_OPEN,
	LINK_CLOSE,
}

struct Token @private {
	TokenKind kind;
	String text; // TEXT and CODE: what is written; DELIMITER: the run
	sz left; // DELIMITER: the markers not paired yet
	bool can_open, can_close; // DELIMITER
	String url; // LINK_CLOSE
}

struct Pair @private {
	sz open, close; // token indices
	SpanKind kind;
}

fn bool is_white(char c) @private => c == ' ' || c == '\t' || c == '\n';

fn bool is_word(char c) @private => c >= 0x80 || c.is_alnum();

fn bool is_escapable(char c) @private => c < 128 && c.is_punct();

fn Inline parse_inline(Document* self, String raw) @private {
	Inline out;
	out.spans.init(self.allocator);
	@pool() {
		List{Token} tokens;
		tokens.tinit();
		tokenize(raw, &tokens);
		List{Pair} pairs;
		pairs.tinit();
		pair_delimiters(&tokens, &pairs);
		write_tokens(self, &tokens, &pairs, &out);
	};
	return out;
}

fn void push_text(List{Token}* tokens, String raw, sz from, sz to) @private {
	if (to > from) tokens.push({ .kind = TEXT, .text = raw[from:to - from] });
}

fn void tokenize(String raw, List{Token}* tokens) @private {
	sz text_from = 0;
	sz link_close = (sz)-1; // where the pending link's "](" starts
	sz link_end = 0; // its ")"
	sz i = 0;
	while (i < raw.len) {
		char c = raw[i];
		if (i == link_close) {
			push_text(tokens, raw, text_from, i);
			tokens.push({ .kind = LINK_CLOSE, .url = raw[i + 2:link_end - i - 2] });
			i = text_from = link_end + 1;
			link_close = (sz)-1;
			continue;
		}
		switch (c) {
			case '\\':
				if (i + 1 < raw.len && is_escapable(raw[i + 1])) {
					push_text(tokens, raw, text_from, i);
					tokens.push({ .kind = TEXT, .text = raw[i + 1:1] });
					i += 2;
					text_from = i;
					continue;
				}
			case '`':
				sz n = run_of(raw[i..], '`');
				sz close = find_backticks(raw, i + n, n);
				if (close == (sz)-1) {
					i += n; // no closing run: the backticks are text
					continue;
				}
				push_text(tokens, raw, text_from, i);
				String code = raw[i + n:close - i - n];
				if (code.len >= 2 && code[0] == ' ' && code[code.len - 1] == ' ') code = code[1:code.len - 2];
				tokens.push({ .kind = CODE, .text = code });
				i = text_from = close + n;
				continue;
			case '*':
			case '_':
			case '~':
				sz n = run_of(raw[i..], c);
				push_text(tokens, raw, text_from, i);
				bool before = i > 0 && !is_white(raw[i - 1]);
				bool after = i + n < raw.len && !is_white(raw[i + n]);
				bool open = after;
				bool close = before;
				if (c == '_') {
					// not inside a word, as in snake_case
					open = after && !(i > 0 && is_word(raw[i - 1]));
					close = before && !(i + n < raw.len && is_word(raw[i + n]));
				}
				tokens.push({ .kind = DELIMITER, .text = raw[i:n], .left = n, .can_open = open, .can_close = close });
				i = text_from = i + n;
				continue;
			case '[':
				if (link_close == (sz)-1) {
					sz[2] target = find_link(raw, i);
					if (target[0] != (sz)-1) {
						push_text(tokens, raw, text_from, i);
						tokens.push({ .kind = LINK_OPEN });
						link_close = target[0];
						link_end = target[1];
						i = text_from = i + 1;
						continue;
					}
				}
			default:
		}
		i++;
	}
	push_text(tokens, raw, text_from, raw.len);
}

// The start of the next run of exactly `n` backticks from `from`, or -1.
fn sz find_backticks(String raw, sz from, sz n) @private {
	sz i = from;
	while (i < raw.len) {
		if (raw[i] != '`') {
			i++;
			continue;
		}
		sz run = run_of(raw[i..], '`');
		if (run == n) return i;
		i += run;
	}
	return (sz)-1;
}

// For a "[" at `open`: where its "](" starts and where the ")" after the url is, or -1 and 0.
fn sz[2] find_link(String raw, sz open) @private {
	for (sz i = open + 1; i + 1 < raw.len; i++) {
		if (raw[i] == '\\') {
			i++;
			continue;
		}
		if (raw[i] == '`') {
			// a code span's text is not the link's end
			sz run = run_of(raw[i..], '`');
			sz close = find_backticks(raw, i + run, run);
			i = (close == (sz)-1 ? i : close) + run - 1;
			continue;
		}
		if (raw[i] == '[') break; // no links inside link text
		if (raw[i] != ']') continue;
		if (raw[i + 1] != '(') break;
		for (sz j = i + 2; j < raw.len; j++) {
			if (raw[j] == ')') return { i, j };
			if (is_white(raw[j])) break;
		}
		break;
	}
	return { (sz)-1, 0 };
}

fn void pair_delimiters(List{Token}* tokens, List{Pair}* pairs) @private {
	List{sz} openers;
	openers.tinit();
	foreach (i, &t : *tokens) {
		if (t.kind != DELIMITER) continue;
		char c = t.text[0];
		while (t.can_close && t.left) {
			sz found = (sz)-1;
			for (sz k = openers.len(); k > 0; k--) {
				Token* o = &(*tokens)[openers[k - 1]];
				if (o.text[0] == c && o.left && (c != '~' || (o.left >= 2 && t.left >= 2))) {
					found = k - 1;
					break;
				}
			}
			if (found == (sz)-1) break;
			sz open = openers[found];
			Token* o = &(*tokens)[open];
			sz n = o.left >= 2 && t.left >= 2 ? 2 : 1;
			SpanKind kind = c == '~' ? STRIKE : n == 2 ? STRONG : EMPHASIS;
			pairs.push({ open, i, kind });
			o.left -= n;
			t.left -= n;
			while (openers.len() > found + 1) (void)openers.pop(); // openers inside it stay text
			if (!o.left) (void)openers.pop();
		}
		if (t.can_open && t.left) openers.push(i);
	}
}

fn void write_tokens(Document* self, List{Token}* tokens, List{Pair}* pairs, Inline* out) @private {
	DString text;
	text.tinit();
	sz[] starts = mem::temp_array(sz, pairs.len());
	sz link_start = 0;
	foreach (i, t : *tokens) {
		switch (t.kind) {
			case TEXT:
				text.append(t.text);
			case CODE:
				sz from = text.len();
				text.append(t.text);
				out.spans.push({ CODE, from, text.len(), "" });
			case LINK_OPEN:
				link_start = text.len();
			case LINK_CLOSE:
				out.spans.push({ LINK, link_start, text.len(), t.url.copy(self.allocator) });
			case DELIMITER:
				foreach (p : *pairs) {
					if (p.close == i) {
						sz k = index_of_pair(pairs, p);
						out.spans.push({ p.kind, starts[k], text.len(), "" });
					}
				}
				text.append_char_repeat(t.text[0], t.left); // the markers that did not pair
				foreach (k, p : *pairs) {
					if (p.open == i) starts[k] = text.len();
				}
		}
	}
	out.text = text.copy_str(self.allocator);
}

fn sz index_of_pair(List{Pair}* pairs, Pair p) @private {
	foreach (k, q : *pairs) {
		if (q.open == p.open && q.close == p.close && q.kind == p.kind) return k;
	}
	return 0;
}
