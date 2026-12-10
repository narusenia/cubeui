module e3ct::test_helpers;
import e3ct;

excuse MISSING;

struct Doc {
	int size;
}

Doc doc = { 5 };

fn Doc*? find(bool there) => there ? &doc : MISSING~;

// `other`, counting the calls.
fn Doc* fallback(int* calls, Doc* other) {
	(*calls)++;
	return other;
}

// Counts the bodies that ran, and passes FAULT's fault on.
fn int? count_with_fault(bool there) {
	int ran;
	e3ct::@with(find(there), FAULT ; Doc* d) {
		ran += d.size;
	}!;
	return ran;
}

module e3ct::absent_test @test;
import e3ct, e3ct::test_helpers;

fn void the_body_runs_only_when_the_value_is_there() {
	int ran;
	e3ct::@with(test_helpers::find(true) ; Doc* d) {
		ran += d.size;
	};
	e3ct::@with(test_helpers::find(false) ; Doc* d) {
		ran += 100;
	};
	test::eq(ran, 5);
}

fn void log_goes_on_without_the_body() {
	int ran;
	e3ct::@with(test_helpers::find(false), LOG ; Doc* d) {
		ran++;
	};
	test::eq(ran, 0);
}

fn void fault_returns_the_absent_values_fault() {
	test::eq(test_helpers::count_with_fault(true)!!, 5);
	if (catch err = test_helpers::count_with_fault(false)) {
		test::eq(err, test_helpers::MISSING);
	} else {
		test::@check(false, "an absent value with FAULT returned no fault");
	}
}

// In the child process, STOP stops the program; the parent sees it end with a failure.
fn void stop_stops_the_program() {
	if (test_helpers::in_child()) {
		e3ct::@with(test_helpers::find(false), STOP ; Doc* d) {
			d.size++;
		};
		return; // went on: the parent sees this test pass and fails
	}
	@pool() {
		test::@check(test_helpers::run_child("stop_stops_the_program").status != 0, "STOP went on");
	};
}

fn void or_else_evaluates_the_fallback_only_when_absent() {
	int fallbacks;
	Doc other = { 9 };
	Doc* a = e3ct::@or_else(test_helpers::find(true), test_helpers::fallback(&fallbacks, &other));
	Doc* b = e3ct::@or_else(test_helpers::find(false), test_helpers::fallback(&fallbacks, &other));
	test::eq(a.size, 5);
	test::eq(b.size, 9);
	test::eq(fallbacks, 1);
}

fn void map_calls_the_function_or_passes_the_fault_on() {
	int? twice = e3ct::@map(test_helpers::find(true), fn int (Doc* d) => d.size * 2);
	test::eq(twice!!, 10);
	int? absent = e3ct::@map(test_helpers::find(false), fn int (Doc* d) => d.size * 2);
	test::eq(@catch(absent), test_helpers::MISSING);
}
