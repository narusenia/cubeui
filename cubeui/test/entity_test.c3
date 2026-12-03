module cubeui::entity_test @test;
import cubeui::entity;

struct Counter { int count; }
alias Counters = entity::Store{Counter};
alias CounterHandle = entity::Handle{Counter};

fn void create_get_and_update()
{
	Counters store;
	store.init(mem);
	defer store.free();
	CounterHandle h = store.create({ 3 });
	store.get(h)!!.count++;
	test::eq(store.get(h)!!.count, 4);
}

fn void released_handle_is_stale()
{
	Counters store;
	store.init(mem);
	defer store.free();
	CounterHandle h = store.create({ 1 });
	store.release(h)!!;
	test::eq(@catch(store.get(h)), entity::STALE_HANDLE);
	test::eq(@catch(store.release(h)), entity::STALE_HANDLE);
}

fn void reused_slot_keeps_old_handle_stale()
{
	Counters store;
	store.init(mem);
	defer store.free();
	CounterHandle old = store.create({ 1 });
	store.release(old)!!;
	CounterHandle fresh = store.create({ 2 });
	test::eq(fresh.index, old.index);
	test::eq(@catch(store.get(old)), entity::STALE_HANDLE);
	test::eq(store.get(fresh)!!.count, 2);
}

fn void zero_handle_is_stale()
{
	Counters store;
	store.init(mem);
	defer store.free();
	store.create({ 1 });
	CounterHandle zero;
	test::eq(@catch(store.get(zero)), entity::STALE_HANDLE);
}
