module qbui @test;
import qbui::entity;

fn void open_window_recognizes_entity_handles_by_their_type_name() {
	test::eq(HANDLE_PREFIX, "qbui::entity::Handle{");
	test::@check(entity::Handle{WindowOptions}::qname.starts_with(HANDLE_PREFIX));
}
