module qbui::kit::diff_view_test;
import qbui, qbui::entity;

// Holds a diff view and counts the decisions it sends.
struct Review {
	entity::Handle{kit::DiffView} view;
	int decisions;
}

fn void Review.decided(&self, Cx* cx) => self.decisions++;

fn void Review.render(&self, Cx* cx) {
	self.view.on_decide(cx, cx.handler(&Review.decided));
	cx.@div({ .flex = COLUMN, .align = START }) {
		cx.@div({ .flex = COLUMN, .w = 500 }) {
			cx.view(self.view);
		};
	};
}

// The kinds of a diff's lines as one letter each: = same, - removed, + added.
macro String @kinds(kit::TextDiff* d) {
	DString out;
	out.tinit();
	foreach (l : d.lines) out.append_char(l.kind == SAME ? '=' : l.kind == REMOVED ? '-' : '+');
	return out.str_view();
}

module qbui::kit::diff_view_test @test;
import qbui, qbui::entity, qbui::kit::headless;

const String NOTO = "../../test/fonts/NotoSansJP.ttf";
const String OLD = "a\nb\nc\nd\ne\nf\ng\nh\ni\nj\nk\n";
const String NEW = "a\nB\nc\nd\ne\nf\ng\nh\ni\nj\nk\nl\n";

fn void the_diff_of_two_texts_gives_the_fewest_changed_lines_in_hunks() {
	kit::TextDiff d = headless::diff_texts(OLD, NEW);
	defer d.free();
	@pool() {
		test::eq(@kinds(&d), "=-+=========+");
	};
	test::eq(d.hunks.len(), 2);
	test::eq(d.lines[1].text, "b");
	test::eq(d.lines[2].text, "B");
	test::eq(d.lines[12].new_line, (sz)11);

	kit::TextDiff e = headless::diff_texts("x\nkeep\ny\n", "keep\nz\n");
	defer e.free();
	@pool() {
		test::eq(@kinds(&e), "-=-+");
	};
}

fn void a_replaced_line_marks_only_what_changed() {
	kit::TextDiff d = headless::diff_texts("let total = 1;\n", "let count = 1;\n");
	defer d.free();
	test::eq(d.lines[0].text[d.lines[0].mark_start:d.lines[0].mark_end - d.lines[0].mark_start], "total");
	test::eq(d.lines[1].text[d.lines[1].mark_start:d.lines[1].mark_end - d.lines[1].mark_start], "count");
}

fn void the_merged_text_takes_the_new_lines_of_accepted_hunks_only() {
	kit::TextDiff d = headless::diff_texts(OLD, NEW);
	defer d.free();
	d.hunks[1].state = ACCEPTED;
	@pool() {
		test::eq(d.merged(tmem), "a\nb\nc\nd\ne\nf\ng\nh\ni\nj\nk\nl\n");
		d.hunks[0].state = ACCEPTED;
		test::eq(d.merged(tmem), NEW);
		d.hunks[1].state = REJECTED;
		d.hunks[0].state = REJECTED;
		test::eq(d.merged(tmem), OLD);
	};
}

fn void accepting_and_rejecting_send_the_message_and_folds_open() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	Review review = { .view = entity::create(&app, kit::diff_view(OLD, NEW, context: 2)) };
	entity::Handle{Review} h = entity::create(&app, review);
	app.set_root(h);
	app.step();
	test::@check(qbui::find_text(app.root_tree(), "5 unchanged lines") != null);
	test::@check(qbui::find_text(app.root_tree(), "f") == null, "folded");

	app.click_element(qbui::find_text(app.root_tree(), "Accept"));
	app.step();
	kit::DiffView* v = review.view.get(&app)!!;
	test::eq(v.decided, (sz)0);
	test::eq(v.diff.hunks[0].state, kit::HunkState.ACCEPTED);
	test::eq(h.get(&app)!!.decisions, 1);
	test::@check(qbui::find_text(app.root_tree(), "Accepted") != null);

	app.click_element(qbui::find_text(app.root_tree(), "Reject"));
	app.step();
	test::eq(v.diff.hunks[1].state, kit::HunkState.REJECTED);
	test::eq(h.get(&app)!!.decisions, 2);

	app.click_element(qbui::find_text(app.root_tree(), "5 unchanged lines"));
	app.step();
	test::@check(qbui::find_text(app.root_tree(), "f") != null, "opened");
}

fn void side_by_side_pairs_the_removed_and_added_lines() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font(NOTO)!!;
	Review review = { .view = entity::create(&app, kit::diff_view("one\ntwo\n", "one\ndeux\n", side_by_side: true)) };
	entity::Handle{Review} h = entity::create(&app, review);
	app.set_root(h);
	app.step();
	Element* two = qbui::find_text(app.root_tree(), "two");
	Element* changed = qbui::find_text(app.root_tree(), "deux");
	test::eq(two.rect.y, changed.rect.y);
	test::@check(two.rect.x < changed.rect.x);
}

fn void accepting_every_hunk_gives_the_new_text_and_rejecting_every_one_the_old() {
	String[*] texts = {
		"",
		"a\n",
		"a\nb\nc\n",
		"c\nb\na\n",
		"a\nx\nb\ny\nc",
		"x\n\n\nx\n",
		"b\nc\nd\ne\n",
		"a\nb\nc\nd\ne\nf"
	};
	foreach (old : texts) {
		foreach (new : texts) {
			kit::TextDiff d = headless::diff_texts(old, new);
			defer d.free();
			@pool() {
				foreach (&hunk : d.hunks) hunk.state = ACCEPTED;
				test::eq(d.merged(tmem), new);
				foreach (&hunk : d.hunks) hunk.state = REJECTED;
				String back = d.merged(tmem);
				// a final line break follows the new text, so compare without it
				test::eq(back.trim_right("\n"), old.trim_right("\n"));
			};
		}
	}
}
