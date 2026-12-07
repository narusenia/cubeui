module rope_test;
import rope, std::core::dstring, std::math;

struct Random {
	uint state;
}

fn uint Random.next(&self, uint n) {
	self.state ^= self.state << 13;
	self.state ^= self.state >> 17;
	self.state ^= self.state << 5;
	return self.state % n;
}

<* Text of `lines` lines of 0 to 79 letters, as a model to check the rope against. *>
fn void fill(DString* s, Random* random, sz lines) {
	for (sz i = 0; i < lines; i++) {
		uint n = random.next(80);
		for (uint j = 0; j < n; j++) s.append_char((char)('a' + j % 26));
		s.append_char('\n');
	}
}

<* `s` written `n` times, in the temp allocator. *>
fn String repeat(String s, sz n) {
	DString d;
	d.init(tmem);
	d.append_string_repeat(s, n);
	return d.str_view();
}

macro void @expect(Buffer* b, String text) {
	@pool() {
		test::eq(b.text.to_string(tmem), text);
	};
}

<* Every line start and the line of every 97th byte agree with a scan of `model`. *>
fn void check_lines(Rope* r, String model) {
	sz line = 0;
	sz start = 0;
	for (sz i = 0; i <= model.len; i++) {
		if (i % 97 == 0) test::eq(r.line_of(i), line);
		if (i == model.len || model[i] != '\n') continue;
		test::eq(r.line_start(line), start);
		line++;
		start = i + 1;
	}
	test::eq(r.line_count(), line + 1);
	test::eq(r.line_start(line), start);
}

module rope_test @test;
import rope, std::core::dstring, std::math, std::collections::list;

fn void lines_split_at_newlines() {
	Rope r = rope::rope(mem, "one\ntwo\n\nfour");
	defer r.free();

	test::eq(r.line_count(), 4);
	test::eq(r.line_start(1), 4);
	test::eq(r.line_start(3), 9);
	test::eq(r.line_of(0), 0);
	test::eq(r.line_of(3), 0);
	test::eq(r.line_of(4), 1);
	test::eq(r.line_of(13), 3);
	String two = r.line(mem, 1);
	defer two.free(mem);
	test::eq(two, "two");
}

fn void an_empty_rope_has_one_empty_line() {
	Rope r = rope::rope(mem);
	defer r.free();

	test::eq(r.len(), 0);
	test::eq(r.line_count(), 1);
	test::eq(r.line_of(0), 0);
	r.insert(0, "x");
	r.remove(0, 1);
	test::eq(r.len(), 0);
}

fn void random_edits_match_a_plain_string() {
	Random random = { 7 };
	DString model;
	model.init(mem);
	defer model.free();
	fill(&model, &random, 400);
	Rope r = rope::rope(mem, model.str_view());
	defer r.free();

	for (int i = 0; i < 3000; i++) {
		sz at = random.next((uint)model.len() + 1);
		if (random.next(3) == 0) {
			sz to = math::min(model.len(), at + random.next(2000));
			if (to > at) model.delete(at, to - at);
			r.remove(at, to);
		} else {
			@pool() {
				// mostly short typing, sometimes a paste longer than a chunk
				String text = random.next(10) == 0 ? repeat("pasted\nlines\n", 60) : "ab\nc"[:random.next(5)];
				model.insert_chars_at(at, text);
				r.insert(at, text);
			};
		}
		test::eq(r.len(), model.len());
	}

	String all = r.to_string(mem);
	defer all.free(mem);
	test::eq(all, model.str_view());
	check_lines(&r, model.str_view());
	sz mid = model.len() / 2;
	sz n = math::min(mid, (sz)1000);
	String part = r.copy(mem, mid, mid + n);
	defer part.free(mem);
	test::eq(part, model.str_view()[mid:n]);
	test::eq(r.byte_at(mid), model[mid]);
}

<*
 The limits of the text buffer: 10 MiB in 200 000 lines, edited 10 000 times, with lookups visiting at most 64 nodes.
*>
fn void a_large_buffer_stays_shallow() {
	Random random = { 11 };
	DString model;
	model.init(mem);
	defer model.free();
	while (model.len() < 10 * 1024 * 1024) fill(&model, &random, 1000);
	Rope r = rope::rope(mem, model.str_view());
	defer r.free();
	test::ge(r.line_count(), 200_000);

	for (int i = 0; i < 10_000; i++) {
		sz at = random.next((uint)r.len());
		if (i % 2) {
			r.remove(at, math::min(r.len(), at + random.next(3000)));
		} else {
			@pool() {
				r.insert(at, repeat("inserted line\n", random.next(100)));
			};
		}
	}
	test::le(r.depth(), 64);
	sz line = r.line_count() / 2;
	test::eq(r.line_of(r.line_start(line)), line);
}

fn void undo_takes_back_a_group() {
	Buffer b = rope::buffer(mem, "abc");
	defer b.free();

	b.replace(0, 0, "1");
	b.replace(4, 4, "2");
	b.checkpoint();
	b.replace(1, 2, "X");
	@expect(&b, "1Xbc2");

	test::eq(b.undo(), true);
	@expect(&b, "1abc2");
	test::eq(b.undo(), true);
	@expect(&b, "abc");
	test::eq(b.undo(), false);

	test::eq(b.redo(), true);
	@expect(&b, "1abc2");
	test::eq(b.redo(), true);
	@expect(&b, "1Xbc2");
	test::eq(b.redo(), false);
}

fn void an_edit_drops_what_could_be_redone() {
	Buffer b = rope::buffer(mem, "abc");
	defer b.free();

	b.replace(0, 1, "");
	b.undo();
	b.replace(3, 3, "d");
	test::eq(b.redo(), false);
	@expect(&b, "abcd");
}

fn void undoing_back_to_the_saved_text_is_not_a_modification() {
	Buffer b = rope::buffer(mem, "abc");
	defer b.free();
	assert(!b.modified());
	b.replace(3, 3, "d");
	assert(b.modified());
	b.mark_saved();
	assert(!b.modified());
	b.checkpoint();
	b.replace(4, 4, "e");
	assert(b.modified());
	b.undo();
	assert(!b.modified());
	b.undo();
	assert(b.modified(), "before the save");
	b.redo();
	b.replace(4, 4, "f"); // the same length as the undone edit, but another one
	assert(b.modified());
}

fn void every_change_is_told_with_its_lines_and_columns() {
	List{rope::Change} told;
	told.init(mem);
	defer told.free();
	rope::Buffer b = rope::buffer(mem, "ab\ncd\nef");
	defer b.free();
	b.on_change = fn void (
		void* data,
		rope::Buffer* buffer,
		rope::Change change
	) => ((List{rope::Change}*)data).push(change);
	b.change_data = &told;

	b.replace(1, 4, "X\nY\nZ"); // "b\nc" becomes "X\nY\nZ": a, X / Y / Zd / ef
	rope::Change c = told[0];
	test::@check(c.start == 1 && c.old_end == 4 && c.new_end == 6);
	test::@check(c.start_line == 0 && c.start_column == 1);
	test::@check(c.old_end_line == 1 && c.old_end_column == 1);
	test::@check(c.new_end_line == 2 && c.new_end_column == 1);

	test::@check(b.undo());
	test::@check(told.len() == 2 && told[1].start == 1 && told[1].old_end == 6 && told[1].new_end == 4);
	test::@check(told[1].old_end_line == 2 && told[1].new_end_line == 1);
	test::@check(b.redo());
	test::eq(told.len(), 3);
	test::eq(told[2].new_end_line, 2);
}
