module qbui::self_handle_test @test;
import qbui, qbui::entity;

// a handle to its own type, declared before the methods the entity module looks for
struct Node {
	entity::Handle{Node} me;
	int stops;
}

fn void Node.stop(&self) => self.stops++;

fn void Node.free(&self) {
}

fn void Node.render(&self, Cx* cx) {
}

fn void Node.update(&self, Cx* cx, int msg) {
}

fn void an_entity_can_hold_a_handle_to_its_own_type() {
	App app;
	app.init(mem);
	defer app.free();
	entity::Handle{Node} h = entity::create(&app, (Node) { });
	h.get(&app)!!.me = h;
	test::eq(h.get(&app)!!.me.index, h.index);
}
