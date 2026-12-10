module synx::fiber_helpers;
import synx, libc, std::os::env, std::os::process, std::os::win32;

struct Turns {
	Fiber* other;
	int[] log;
	usz* at;
	int id;
}

// Logs its id and a local three times, suspending after each.
fn void take_turns(void* arg) {
	Turns* t = arg;
	int local = t.id * 100;
	for (int i = 0; i < 3; i++) {
		local++;
		t.log[(*t.at)++] = local;
		t.other.suspend();
	}
}

// Takes about 1 KiB of stack for each call, up to `limit` calls.
fn int dig(int depth, int limit) @noinline {
	char[1024] buffer;
	buffer[depth % buffer.len] = (char)depth;
	if (depth >= limit) return buffer[0];
	return dig(depth + 1, limit) + buffer[depth % buffer.len];
}

fn void overflow(void* arg) {
	dig(0, (int)(synx::DEFAULT_STACK / 1024) * 4); // four times what the stack holds
}

const String CHILD = "SYNX_OVERFLOW_CHILD";

// This test program's own path, to run one of its tests in a child process.
fn String? self_path() {
	$switch:
		$case env::DARWIN:
			return env::executable_path();
		$case env::LINUX:
			char[4096] buffer;
			sz n = libc::readlink("/proc/self/exe", &buffer, buffer.len);
			if (n <= 0) return NOT_FOUND~;
			return ((String)buffer[:n]).tcopy();
		$case env::WIN32:
			char[4096] buffer;
			uint n = win32::getModuleFileNameA(null, (Win32_LPSTR)&buffer, buffer.len);
			if (!n) return NOT_FOUND~;
			return ((String)buffer[:n]).tcopy();
		$default:
			return NOT_FOUND~;
	$endswitch
}

module synx::fiber_test @test;
import synx, synx::fiber_helpers, std::os::env, std::os::process;

fn void two_fibers_take_turns_and_keep_their_locals() {
	Fiber a, b;
	int[6] log;
	usz at;
	Turns ta = { &a, log[..], &at, 1 };
	Turns tb = { &b, log[..], &at, 2 };
	a.init(&fiber_helpers::take_turns, &ta)!!;
	defer a.free();
	b.init(&fiber_helpers::take_turns, &tb)!!;
	defer b.free();

	while (!a.done || !b.done) {
		if (!a.done) a.resume();
		if (!b.done) b.resume();
	}
	test::eq(log, (int[6]) { 101, 201, 102, 202, 103, 203 });
}

fn void a_fiber_ends_when_its_function_returns() {
	Fiber f;
	int[3] log;
	usz at;
	Turns t = { &f, log[..], &at, 7 };
	f.init(&fiber_helpers::take_turns, &t)!!;
	defer f.free();
	for (int i = 0; i < 3; i++) {
		f.resume();
		test::@check(!f.done);
	}
	f.resume();
	test::@check(f.done);
	test::eq(log, (int[3]) { 701, 702, 703 });
}

// In the child process, the fiber overflows its stack; the guard page must stop the program before it returns.
fn void a_fiber_that_overflows_its_stack_stops_the_program() {
	if (env::tget_var(fiber_helpers::CHILD) ?? "" == "1") {
		Fiber f;
		f.init(&fiber_helpers::overflow)!!;
		f.resume();
		return; // past the guard page: the parent sees this test pass and fails
	}
	@pool() {
		String self = fiber_helpers::self_path()!!;
		env::set_var(fiber_helpers::CHILD, "1");
		defer env::clear_var(fiber_helpers::CHILD);
		String[*] command = { self, "--test-filter", "a_fiber_that_overflows_its_stack_stops_the_program" };
		int status = process::run(command[..], INHERIT_ENV)!!;
		test::@check(status != 0, "the child overflowed its fiber's stack and went on");
	};
}
