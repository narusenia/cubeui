module cubeui::icon_test @test;
import cubeui, std::collections::list, std::math;

const String RING = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 20 10">
  <path fill-rule="evenodd" d="M5 0a5 5 0 1 1 0 10A5 5 0 1 1 5 0zm0 2a3 3 0 1 0 0 6 3 3 0 1 0 0-6z"/>
  <path fill="none" stroke="currentColor" stroke-width="2" d="M12,5h6"/>
</svg>`;

fn void svg_paths_keep_their_view_box_fill_rule_and_stroke() {
	App app;
	app.init(mem);
	defer app.free();

	Icon icon = app.icon(RING)!!;
	IconData* data = app.icons[(sz)icon.id - 1];
	test::@check(data.view_box == (float[4]) { 0, 0, 20, 10 });
	test::eq(data.shapes.len(), 2);
	test::@check(data.shapes[0].filled && data.shapes[0].rule == EVEN_ODD && !data.shapes[0].stroked);
	test::@check(!data.shapes[1].filled && data.shapes[1].stroked && data.shapes[1].stroke_width == 2);

	@pool() {
		Polyline line;
		line.init(tmem);
		data.shapes[0].path.flatten(&line);
		test::eq(line.runs.len(), 2); // the ring and its hole
		foreach (p : line.run_points(line.runs[1])) {
			test::@check(math::abs((p - (float[<2>]) { 5, 5 }).length() - 3) < 0.05f, "hole point %s", p);
		}
		Polyline bar;
		bar.init(tmem);
		data.shapes[1].path.flatten(&bar);
		test::@check(bar.points[1] == (float[<2>]) { 18, 5 }); // `h6` is relative
	};
}

fn void svg_without_paths_is_unreadable() {
	App app;
	app.init(mem);
	defer app.free();
	test::@check(@catch(app.icon("<svg viewBox=\"0 0 1 1\"></svg>")) == cubeui::ICON_UNREADABLE);
}

enum Marks : (String svg) {
	DOT { `<svg viewBox="0 0 4 2"><path d="M0 0H4V2H0Z"/></svg>` },
}

struct Row {
	int unused;
}

fn void Row.render(&self, Cx* cx) {
	cx.@div({ .align = START }) {
		cx.icon(Marks.DOT, { .h = 10 });
		cx.icon(IconName.CHECK);
		cx.text("x", { .font_size = 12 });
	};
}

fn void icon_elements_take_their_size_from_the_style_or_the_text() {
	App app;
	app.init(mem);
	defer app.free();
	entity::create{Row}(&app, { });
	app.frame();
	Element* root = app.root_tree();
	@pool() {
		cubeui::layout(root, 200, 100, tmem, &app.fonts);
	};
	Element* dot = root.first_child;
	Element* check = dot.next;
	test::eq(dot.rect.w, 20); // the view box is twice as wide as high
	test::eq(dot.rect.h, 10);
	test::eq(check.rect.w, app.theme.font_size);
	test::eq(app.icons.len(), 2); // each enum value is read once
	app.frame();
	test::eq(app.icons.len(), 2);
}

fn void svg_without_a_usable_size_falls_back_to_24() {
	App app;
	app.init(mem);
	defer app.free();
	Icon icon = app.icon(`<svg width="0" height="-3"><path d="M0 0L10 10"/></svg>`)!!;
	test::@check(app.icons[(sz)icon.id - 1].view_box == (float[4]) { 0, 0, 24, 24 });
}
