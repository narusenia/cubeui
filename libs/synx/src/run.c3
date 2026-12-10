// Running a coroutine without a host: a scheduler of its own, polled with the system clock until the coroutine ends.
module synx;
import std::thread, std::time;

struct RunWaker @private {
	Mutex lock;
	ConditionVariable woken;
	bool pending; // a promise was completed since the loop last looked
}

fn void wake_run(void* data) @private {
	RunWaker* w = data;
	w.lock.lock();
	w.pending = true;
	(void)w.woken.signal();
	w.lock.unlock();
}

<*
 Run `f(arg)` as a coroutine on a scheduler of its own, on this thread, until it ends: its value or fault. The loop
 reads the system clock and sleeps until the next timer or a completed promise. For a program without a host loop.
*>
macro run(f, arg, sz stack = DEFAULT_STACK) {
	var $Value = $Typefrom($Typeof(f)::returns.inner);
	var $Argument = $Typefrom($Typeof(f)::params[0].type);
	return run_main{$Value, $Argument}(f, arg, stack);
}

module synx <Value, Argument>;
import std::thread, std::time;

fn Value? run_main(TaskFn f, Argument arg, sz stack) @private {
	RunWaker waker;
	waker.lock.init()!!;
	defer (void)waker.lock.destroy();
	waker.woken.init()!!;
	defer (void)waker.woken.destroy();
	Scheduler s;
	s.init(&wake_run, &waker);
	defer s.free();
	Coroutine* co = start_coroutine(&s, &run_block, Block::size, stack, 0, true)!;
	*(Block*)co.block = { .f = f, .arg = arg };

	Clock start = clock::now();
	while (co.state != DONE) {
		Duration next = s.poll(start.to_now().to_duration());
		if (co.state == DONE || s.has_ready()) continue;
		waker.lock.lock();
		if (!waker.pending) {
			if (next == NEVER) {
				(void)waker.woken.wait(&waker.lock);
			} else {
				Duration left = next - start.to_now().to_duration();
				if (left > (Duration)0) (void)waker.woken.wait_timeout(&waker.lock, left);
			}
		}
		waker.pending = false;
		waker.lock.unlock();
	}

	fault failed = co.failed;
	$if Value::typeid != void::typeid:
		Value result = ((Block*)co.block).result;
	$endif
	give_back(&s, co);
	if (failed) return failed~;
	$if Value::typeid != void::typeid:
		return result;
	$endif
}
