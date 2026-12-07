module qbui::sx_test @test;
import qbui;

fn void every_style_field_has_a_chain_method() {
	$foreach $m : Style::members:
		$assert $defined(Sx.$eval($m.name)) : "Sx lacks a method for a Style field";
	$endforeach
}

fn void a_chain_sets_the_same_fields_as_a_literal() {
	Style chained = qbui::sx().col().center().grow(1).p(16).rounded(4).bg(qbui::rgb(0x1a1a1a))
		.hover({ .bg = qbui::rgb(0x2a2a2a) })
		.nowrap();
	Style literal = {
		.flex = COLUMN,
		.align = CENTER,
		.justify = CENTER,
		.grow = 1,
		.p = 16,
		.rounded = 4,
		.bg = qbui::rgb(0x1a1a1a),
		.hover = { .bg = qbui::rgb(0x2a2a2a) },
		.nowrap = true
	};
	test::eq(((char*)&chained)[:Style::size], ((char*)&literal)[:Style::size]);
}
