// Work and an entity for the tests; a module of its own, since every function of a @test module is a test.
module qbui::task_test_support;
import qbui, qbui::entity, std::thread, std::core::string;

struct Slept {
	int ms;
}

fn Slept sleep_for(int ms) {
	thread::sleep_ms(ms);
	return { ms };
}

// Format in temp memory, as file and path helpers do, and return only a length.
fn Slept measure_in_temp(int n) {
	@pool() {
		return { (int)string::tformat("%s", "abcdefghij"[:n]).len };
	};
}

struct Collector {
	int[8] got;
	int count;
}

fn void Collector.update(&self, Cx* cx, Slept msg) => self.got[self.count++] = msg.ms;

alias CollectorHandle = entity::Handle{Collector};

// Frame until `count` results arrived, or about two seconds passed.
fn void wait_for(App* app, CollectorHandle h, int count) {
	for (int i = 0; i < 400 && h.get(app)!!.count < count; i++) {
		thread::sleep_ms(5);
		if (app.needs_frame()) app.frame();
	}
}

// What a task waits on until an entity's stop opens it; a task that waits two seconds gives up.
bool gate;
bool timed_out;

fn Slept wait_for_gate(int unused) {
	for (int i = 0; i < 400 && !@atomic_load(gate); i++) thread::sleep_ms(5);
	if (!@atomic_load(gate)) timed_out = true;
	return { 0 };
}

struct Gatekeeper {
	int unused;
}

fn void Gatekeeper.update(&self, Cx* cx, Slept msg) {
}

fn void Gatekeeper.stop(&self) => @atomic_store(gate, true);

module qbui::task_test @test;
import qbui, qbui::entity, qbui::task_test_support;

fn void results_reach_update_in_the_order_the_tasks_finish() {
	App app;
	app.init(mem);
	defer app.free();
	CollectorHandle h = entity::create(&app, (Collector) { });

	// wide gaps, so a slow machine starting threads late does not change the order
	h.spawn(&app, &task_test_support::sleep_for, 600)!!;
	h.spawn(&app, &task_test_support::sleep_for, 0)!!;
	h.spawn(&app, &task_test_support::sleep_for, 300)!!;
	task_test_support::wait_for(&app, h, 3);

	Collector* c = h.get(&app)!!;
	test::eq(c.count, 3);
	test::eq(c.got[0], 0);
	test::eq(c.got[1], 300);
	test::eq(c.got[2], 600);
	test::@check(app.tasks.len() == 0, "%d tasks left", app.tasks.len());
}

fn void the_result_for_a_released_entity_is_dropped() {
	App app;
	app.init(mem);
	defer app.free();
	CollectorHandle gone = entity::create(&app, (Collector) { });
	CollectorHandle stays = entity::create(&app, (Collector) { });

	gone.spawn(&app, &task_test_support::sleep_for, 0)!!;
	stays.spawn(&app, &task_test_support::sleep_for, 20)!!;
	gone.release(&app)!!;
	task_test_support::wait_for(&app, stays, 1);

	test::eq(stays.get(&app)!!.count, 1);
}

fn void freeing_the_app_waits_for_running_tasks() {
	App app;
	app.init(mem);
	CollectorHandle h = entity::create(&app, (Collector) { });

	h.spawn(&app, &task_test_support::sleep_for, 50)!!;
	app.free(); // the test runner fails on leaks, so the late result must be freed too
}

fn void one_pool_worker_runs_tasks_in_the_order_they_were_spawned() {
	App app;
	app.init(mem);
	defer app.free();
	app.start_task_pool(1)!!;
	CollectorHandle h = entity::create(&app, (Collector) { });

	h.spawn(&app, &task_test_support::sleep_for, 60)!!;
	h.spawn(&app, &task_test_support::sleep_for, 0)!!;
	task_test_support::wait_for(&app, h, 2);

	Collector* c = h.get(&app)!!;
	test::eq(c.count, 2);
	test::eq(c.got[0], 60);
	test::eq(c.got[1], 0);
}

fn void a_pool_runs_more_tasks_than_it_has_workers() {
	App app;
	app.init(mem);
	defer app.free();
	app.start_task_pool(2)!!;
	CollectorHandle h = entity::create(&app, (Collector) { });

	for (int i = 0; i < 6; i++) h.spawn(&app, &task_test_support::sleep_for, 10)!!;
	task_test_support::wait_for(&app, h, 6);

	test::eq(h.get(&app)!!.count, 6);
	test::@check(app.task_queue.len() == 0, "%d tasks queued", app.task_queue.len());
}

fn void freeing_the_app_drops_tasks_still_queued_for_the_pool() {
	App app;
	app.init(mem);
	app.start_task_pool(1)!!;
	CollectorHandle h = entity::create(&app, (Collector) { });

	for (int i = 0; i < 3; i++) h.spawn(&app, &task_test_support::sleep_for, 30)!!;
	app.free(); // waits for the running task only; the leak check covers the dropped ones
}

fn void freeing_the_app_stops_entities_before_it_waits_for_their_tasks() {
	App app;
	app.init(mem);
	entity::Handle{Gatekeeper} h = entity::create(&app, (Gatekeeper) { });
	h.spawn(&app, &task_test_support::wait_for_gate, 0)!!;
	app.free();
	test::@check(task_test_support::gate && !task_test_support::timed_out, "the task was let go, not timed out");
}

fn void cx_spawn_sends_the_result_to_the_entity_of_the_context() {
	App app;
	app.init(mem);
	defer app.free();
	CollectorHandle h = entity::create(&app, (Collector) { });
	Cx cx = { .app = &app, .entity = h.index }; // as update gets it

	cx.spawn(&task_test_support::sleep_for, 0)!!;
	task_test_support::wait_for(&app, h, 1);
	test::eq(h.get(&app)!!.count, 1);
}

fn void work_can_use_temp_memory_on_its_worker() {
	App app;
	app.init(mem);
	defer app.free();
	CollectorHandle h = entity::create(&app, (Collector) { });

	h.spawn(&app, &task_test_support::measure_in_temp, 7)!!;
	task_test_support::wait_for(&app, h, 1);
	test::eq(h.get(&app)!!.got[0], 7);
}
