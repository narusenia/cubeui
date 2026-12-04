module cubeui::entity_test @test;
import cubeui::entity;

struct Counter {
	int count;
}
alias CounterHandle = entity::Handle{Counter};

fn void create_get_and_update() {
	entity::Store store;
	store.init(mem);
	defer store.free();

	CounterHandle h = entity::create(&store, { 3 });
	h.get(&store)!!.count++;

	test::eq(h.get(&store)!!.count, 4);
}

fn void released_handle_is_stale() {
	entity::Store store;
	store.init(mem);
	defer store.free();

	CounterHandle h = entity::create(&store, { 1 });
	h.release(&store)!!;

	test::eq(@catch(h.get(&store)), entity::STALE_HANDLE);
	test::eq(@catch(h.release(&store)), entity::STALE_HANDLE);
}

fn void reused_slot_keeps_old_handle_stale() {
	entity::Store store;
	store.init(mem);
	defer store.free();

	CounterHandle old = entity::create(&store, { 1 });
	old.release(&store)!!;
	CounterHandle fresh = entity::create(&store, { 2 });

	test::eq(fresh.index, old.index);
	test::eq(@catch(old.get(&store)), entity::STALE_HANDLE);
	test::eq(fresh.get(&store)!!.count, 2);
}

fn void zero_handle_is_stale() {
	entity::Store store;
	store.init(mem);
	defer store.free();

	entity::create{Counter}(&store, { 1 });
	CounterHandle zero;

	test::eq(@catch(zero.get(&store)), entity::STALE_HANDLE);
}

fn void pointer_survives_later_creates() {
	entity::Store store;
	store.init(mem);
	defer store.free();

	CounterHandle h = entity::create(&store, { 7 });
	Counter* p = h.get(&store)!!;
	for (int i = 0; i < 100; i++) entity::create{Counter}(&store, { i });

	test::eq(p.count, 7);
	test::eq((sz)p, (sz)h.get(&store)!!);
}
