module synx::coroutine_helpers;
import synx, std::thread, std::time;

excuse BAD;

struct Log {
	int defers;
	int resumed;
	fault got;
	bool flag;
}

struct CoTurns {
	int id;
	int[] log;
	usz* at;
}

fn void? take_turns(CoTurns* t) {
	int local = t.id * 100;
	for (int i = 0; i < 3; i++) {
		local++;
		t.log[(*t.at)++] = local;
		synx::yield()!;
	}
}

fn void? sleep_a_second(Log* log) {
	defer log.defers++;
	if (catch err = synx::sleep(time::SEC)) {
		log.got = err;
		return err~;
	}
	log.resumed++;
}

fn void? fail_after(int ms) {
	synx::sleep(ms * time::MS)!;
	return BAD~;
}

fn int? parent_of_a_failing_child(Log* log) {
	synx::go(&sleep_a_second, log)!;
	synx::go(&fail_after, 10)!;
	synx::sleep(time::SEC)!; // interrupted by the child's fault
	return 1;
}

fn void? set_flag_later(Log* log) {
	synx::sleep(20 * time::MS)!;
	log.flag = true;
}

fn int? parent_that_returns_at_once(Log* log) {
	synx::go(&set_flag_later, log)!;
	return 2;
}

fn int? twice(int x) => x * 2;

fn void? await_twice(Log* log) {
	Task{int} t = synx::go(&twice, 4)!;
	test::eq(t.await()!, 8);
	if (catch err = t.await()) log.got = err;
}

fn void? sleep_100_ms(Log* log) {
	synx::sleep(100 * time::MS)!;
	log.flag = true;
}

fn void? timed(Log* log, Duration work) {
	synx::@timeout(50 * time::MS) {
		synx::sleep(work)!;
		log.resumed++;
	}!;
}

fn void? record_timeout(Log* log) {
	if (catch err = timed(log, time::SEC)) log.got = err;
}

fn void? record_in_time(Log* log) {
	if (catch err = timed(log, 10 * time::MS)) log.got = err;
}

fn int worker(void* arg) {
	Promise{int}* p = arg;
	thread::sleep(20 * time::MS);
	p.complete(99);
	return 0;
}

fn int? await_a_worker(int add) {
	Promise{int} p;
	Future{int} f = synx::future(&p)!;
	Thread t;
	t.create(&worker, &p)!!;
	defer (void)t.join();
	return f.await()! + add;
}

fn void? send_three(Channel{int}* ch) {
	defer ch.close();
	for (int i = 1; i <= 3; i++) ch.send(i)!;
}

struct Received {
	int[4] values;
	usz count;
	fault last;
}

fn void? receive_all(Received* r) {
	Channel{int} ch;
	ch.init(1);
	defer ch.free();
	Task{void} sender = synx::go(&send_three, &ch)!;
	while (true) {
		int? v = ch.recv();
		if (catch err = v) {
			r.last = err;
			break;
		}
		r.values[r.count++] = v;
	}
	sender.await()!;
}

Promise{int} pending;
int freed_value;

fn void free_int(int v) => freed_value = v;

fn void? await_pending(Log* log) {
	Future{int} f = synx::future(&pending, &free_int)!;
	if (catch err = f.await()) log.got = err;
}

fn int? twice_later(int x) {
	synx::sleep(10 * time::MS)!;
	return x * 2;
}

struct Owned {
	Task{int} task;
	int got;
}

// Awaits a task the scheduler owns, which another coroutine started.
fn void? await_owned(Owned* o) {
	o.got = o.task.await()!;
}

fn void? zero_timeout_then_sleep(Log* log) {
	synx::@timeout((Duration)0) {
	}!;
	if (catch err = synx::sleep(10 * time::MS)) {
		log.got = err;
		return err~;
	}
	log.resumed++;
}

fn void? child_times_out(int unused) {
	synx::@timeout(10 * time::MS) {
		synx::sleep(time::SEC)!;
	}!;
}

fn void? parent_of_a_timing_out_child(Log* log) {
	synx::go(&child_times_out, 0)!;
}

int values_freed;

fn void count_free(int value) => values_freed++;

struct Completed {
	Promise{int} promise;
	Log log;
}

// Waits on a future that another coroutine completes and then cancels in the same poll.
fn void? wait_on_future(Completed* c) {
	Future{int} f = synx::future(&c.promise, &count_free)!;
	if (catch err = f.await()) c.log.got = err;
}

module synx::coroutine_test @test;
import synx, synx::coroutine_helpers, std::time;

fn void two_coroutines_take_turns_and_keep_their_locals() {
	Scheduler s;
	s.init();
	defer s.free();
	int[6] log;
	usz at;
	CoTurns a = { 1, log[..], &at };
	CoTurns b = { 2, log[..], &at };
	s.go(&coroutine_helpers::take_turns, &a)!!;
	s.go(&coroutine_helpers::take_turns, &b)!!;
	for (int i = 0; i < 5; i++) s.poll((Duration)0);
	test::eq(log, (int[6]) { 101, 201, 102, 202, 103, 203 });
	test::@check(!s.busy());
}

fn void a_cancelled_coroutine_gets_cancelled_runs_its_defers_and_gives_its_stack_back() {
	Scheduler s;
	s.init();
	defer s.free();
	Log log;
	Task{void} t = s.go(&coroutine_helpers::sleep_a_second, &log)!!;
	s.poll((Duration)0);
	sz pooled = s.stacks.len();
	t.cancel();
	s.poll((Duration)0);
	test::eq(log.got, synx::CANCELLED);
	test::eq(log.defers, 1);
	test::@check(t.done());
	test::eq(s.stacks.len(), pooled + 1);
	s.poll(2 * time::SEC);
	test::eq(log.resumed, 0);
}

fn void a_childs_fault_cancels_its_siblings_and_reaches_the_parent() {
	Log log;
	int? result = synx::run(&coroutine_helpers::parent_of_a_failing_child, &log);
	test::eq(@catch(result), coroutine_helpers::BAD);
	test::eq(log.defers, 1);
	test::eq(log.resumed, 0);
	test::eq(log.got, synx::CANCELLED);
}

fn void a_parent_waits_for_its_children() {
	Log log;
	test::eq(synx::run(&coroutine_helpers::parent_that_returns_at_once, &log)!!, 2);
	test::@check(log.flag);
}

fn void an_awaited_task_handle_goes_stale() {
	Log log;
	synx::run(&coroutine_helpers::await_twice, &log)!!;
	test::eq(log.got, synx::STALE_TASK);
}

fn void waits_outside_a_coroutine_give_not_in_coroutine() {
	test::eq(@catch(synx::sleep(time::MS)), synx::NOT_IN_COROUTINE);
	test::eq(@catch(synx::yield()), synx::NOT_IN_COROUTINE);
}

fn void a_coroutine_waiting_for_a_future_completed_on_another_thread_resumes_with_its_value() {
	test::eq(synx::run(&coroutine_helpers::await_a_worker, 1)!!, 100);
}

fn void a_sleep_ends_when_poll_is_given_its_time() {
	Scheduler s;
	s.init();
	defer s.free();
	Log log;
	s.go(&coroutine_helpers::sleep_100_ms, &log)!!;
	test::eq(s.poll((Duration)0), 100 * time::MS);
	s.poll(50 * time::MS);
	test::@check(!log.flag);
	s.poll(100 * time::MS);
	test::@check(log.flag);
}

fn void a_timeout_cancels_its_body_when_it_runs_late() {
	Scheduler s;
	s.init();
	defer s.free();
	Log late;
	Log in_time;
	s.go(&coroutine_helpers::record_timeout, &late)!!;
	s.go(&coroutine_helpers::record_in_time, &in_time)!!;
	s.poll((Duration)0);
	s.poll(10 * time::MS);
	s.poll(50 * time::MS);
	test::eq(late.got, synx::TIMED_OUT);
	test::eq(late.resumed, 0);
	test::@check(!in_time.got);
	test::eq(in_time.resumed, 1);
}

fn void a_channel_passes_values_in_order_then_gives_closed() {
	Scheduler s;
	s.init();
	defer s.free();
	Received r;
	s.go(&coroutine_helpers::receive_all, &r)!!;
	for (int i = 0; i < 20; i++) s.poll((Duration)0);
	test::eq(r.count, (usz)3);
	test::eq(r.values[:3], (int[3]) { 1, 2, 3 }[..]);
	test::eq(r.last, synx::CLOSED);
}

fn void completing_a_promise_whose_waiter_was_cancelled_returns_false_and_frees_the_value() {
	Scheduler s;
	s.init();
	defer s.free();
	Log log;
	Task{void} t = s.go(&coroutine_helpers::await_pending, &log)!!;
	s.poll((Duration)0);
	t.cancel();
	s.poll((Duration)0);
	test::eq(log.got, synx::CANCELLED);
	coroutine_helpers::freed_value = 0;
	test::@check(!coroutine_helpers::pending.complete(7));
	test::eq(coroutine_helpers::freed_value, 7);
}

fn void finish_runs_a_cancelled_task_to_its_end_now() {
	Scheduler s;
	s.init();
	defer s.free();
	Log log;
	Log other;
	Task{void} t = s.go(&coroutine_helpers::sleep_a_second, &log)!!;
	s.go(&coroutine_helpers::sleep_100_ms, &other)!!;
	s.poll((Duration)0);
	t.finish();
	test::eq(log.got, synx::CANCELLED);
	test::eq(log.defers, 1);
	test::@check(t.done());
	test::@check(!other.flag);
}

fn void a_given_back_slot_is_used_again_with_a_new_generation() {
	Scheduler s;
	s.init();
	defer s.free();
	Task{int} first = s.go(&coroutine_helpers::twice, 1)!!;
	s.poll((Duration)0);
	test::@check(first.done());
	Task{int} second = s.go(&coroutine_helpers::twice, 2)!!;
	test::eq(second.index, first.index);
	test::@check(second.generation != first.generation);
	s.poll((Duration)0);
	test::@check(second.done());
}

fn void a_coroutine_awaits_a_task_the_scheduler_owns() {
	Scheduler s;
	s.init();
	defer s.free();
	coroutine_helpers::Owned o = { .task = s.go(&coroutine_helpers::twice_later, 21)!! };
	Task{void} waiter = s.go(&coroutine_helpers::await_owned, &o)!!;
	s.poll((Duration)0);
	s.poll(10 * time::MS);
	s.poll(10 * time::MS);
	test::eq(o.got, 42);
	test::@check(waiter.done());
	test::@check(!s.busy());
}

fn void a_timeout_of_zero_at_time_zero_leaves_later_waits_alone() {
	Scheduler s;
	s.init();
	defer s.free();
	Log log;
	s.go(&coroutine_helpers::zero_timeout_then_sleep, &log)!!;
	s.poll((Duration)0);
	s.poll(5 * time::MS);
	s.poll(10 * time::MS);
	test::eq(log.got, (fault) { });
	test::eq(log.resumed, 1);
}

fn void a_child_that_times_out_fails_its_parent() {
	Log log;
	test::eq(@catch(synx::run(&coroutine_helpers::parent_of_a_timing_out_child, &log)), synx::TIMED_OUT);
}

fn void a_value_that_came_before_a_cancel_is_freed() {
	Scheduler s;
	s.init();
	defer s.free();
	coroutine_helpers::values_freed = 0;
	coroutine_helpers::Completed c;
	Task{void} t = s.go(&coroutine_helpers::wait_on_future, &c)!!;
	s.poll((Duration)0);
	test::@check(c.promise.complete(5));
	t.cancel();
	s.poll((Duration)0);
	test::eq(c.log.got, synx::CANCELLED);
	test::eq(coroutine_helpers::values_freed, 1);
}
