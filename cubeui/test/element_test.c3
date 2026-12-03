module cubeui::element_test @test;
import cubeui, cubeui::entity, flex;

struct Panel { int unused; }
fn void Panel.render(&self, Cx* cx)
{
	cx.@div({ .flex = ROW, .gap = 10, .p = 5, .align = START, .bg = cubeui::rgb(0x202020) })
	{
		cx.@div({ .w = 20, .h = 10, .rounded = 4 }) {};
		cx.@div({ .grow = 1, .h = 15, .border = 1, .hover = { .bg = cubeui::rgb(0xff0000) } }) {};
	};
}

fn void macros_build_a_tree_that_lays_out()
{
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Panel} h = entity::create(&app.entities, {});
	app.frame();
	Element* root = app.entities.slots[h.index].tree;
	@pool()
	{
		cubeui::layout(root, 200, 100, tmem);
	};
	Element* a = root.first_child;
	Element* b = a.next;
	test::eq(b.next, null);
	test::eq(root.rect.w, 200);
	test::eq(a.rect.x, 5);
	test::eq(a.rect.w, 20);
	test::eq(b.rect.x, 35);
	test::eq(b.rect.w, 160); // grows into the rest: 200 - 2*5 - 20 - 10
	test::eq(b.style.hover.bg.r, 255);
}
