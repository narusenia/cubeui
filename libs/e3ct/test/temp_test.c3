module e3ct::temp_test @test;
import e3ct, e3ct::test_helpers, std::io;

fn void a_temp_reads_inside_its_pool_and_pools_nested_in_it() {
	e3ct::@pool() {
		Temp{String} t = e3ct::temp(string::tformat("%d", 42));
		test::eq(t.get(), "42");
		e3ct::@pool() {
			test::eq(t.get(), "42");
		};
		test::eq(t.get(), "42");
	};
}

fn void a_temp_made_in_a_standard_pool_counts_for_the_e3ct_pool_around_it() {
	e3ct::@pool() {
		Temp{int} t;
		@pool() {
			t = e3ct::temp(7);
		};
		test::eq(t.get(), 7); // missed, not stopped: the standard pool has no generation
	};
}

fn void a_temp_made_outside_every_pool_always_reads() {
	Temp{int} t = e3ct::temp(3);
	e3ct::@pool() {
		test::eq(t.get(), 3);
	};
	test::eq(t.get(), 3);
}

// In the child process a Temp read after its pool ended stops the program, saying where it was made.
fn void a_temp_read_after_its_pool_ended_stops_the_program() {
	if (test_helpers::in_child()) {
		Temp{int} t;
		e3ct::@pool() {
			t = e3ct::temp(5);
		};
		e3ct::@pool() {
			// a later pool, alive, but not the one t was made in
			io::printfn("%d", t.get());
		};
		return; // went on: the parent sees this test pass and fails
	}
	@pool() {
		ChildRun run = test_helpers::run_child("a_temp_read_after_its_pool_ended_stops_the_program");
		test::@check(run.status != 0, "the read went on");
		test::@check(run.output.contains("after its pool ended, made at temp_test.c3:"), "no place in: %s", run.output);
	};
}
