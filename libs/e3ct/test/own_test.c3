module e3ct::test_helpers;

struct Counted {
	int* frees;
}

fn void Counted.free(&self) => (*self.frees)++;

module e3ct::own_test @test;
import e3ct, e3ct::test_helpers, std::io;

fn void free_calls_the_values_own_free() {
	int frees;
	Own{Counted} c = e3ct::own((Counted) { &frees });
	c.free();
	test::eq(frees, 1);
	test::eq(c.value.frees, null);
}

fn void free_frees_a_heap_pointer_and_a_string() {
	Own{int*} n = e3ct::own(mem::new(int, 3)); // the test's leak check sees it freed
	test::eq(*n.get(), 3);
	n.free();
	test::eq(n.value, null);
	Own{String} s = e3ct::own(string::format(mem, "%d", 42));
	test::eq(s.get(), "42");
	s.free();
}

fn void free_of_a_heap_value_with_a_free_method_frees_both() {
	int frees;
	Own{Counted*} c = e3ct::own(mem::new(Counted, { &frees })); // the test's leak check sees the Counted freed
	c.free();
	test::eq(frees, 1);
}

fn void move_empties_the_source() {
	int frees;
	Own{Counted} a = e3ct::own((Counted) { &frees });
	Own{Counted} b = a.move();
	test::eq(a.value.frees, null);
	test::eq(b.get().frees, &frees);
	b.free();
	test::eq(frees, 1);
}

fn void a_release_build_keeps_only_the_value() {
	$if !env::COMPILER_SAFE_MODE:
		$assert Own{int*}::size == uptr::size;
	$endif
}

// In the child process each misuse stops the program, saying where the value was made (the line of `own`).
macro void @misuse(String name; @body()) {
	if (test_helpers::in_child()) {
		@body();
		return; // went on: the parent sees this test pass and fails
	}
	@pool() {
		ChildRun run = test_helpers::run_child(name);
		test::@check(run.status != 0, "%s went on", name);
		test::@check(run.output.contains("made at"), "no place in: %s", run.output);
		test::@check(run.output.contains("own_test.c3:"), "no place in: %s", run.output);
	};
}

fn void a_second_free_of_a_copy_stops_the_program() {
	@misuse("a_second_free_of_a_copy_stops_the_program") {
		Own{int*} a = e3ct::own(mem::new(int));
		Own{int*} copy = a;
		a.free();
		copy.free();
	};
}

fn void a_use_after_free_stops_the_program() {
	@misuse("a_use_after_free_stops_the_program") {
		Own{int*} a = e3ct::own(mem::new(int));
		Own{int*} copy = a;
		a.free();
		io::printfn("%d", *copy.get());
	};
}

fn void a_use_after_move_stops_the_program() {
	@misuse("a_use_after_move_stops_the_program") {
		Own{int*} a = e3ct::own(mem::new(int));
		Own{int*} copy = a;
		Own{int*} b = a.move();
		defer b.free();
		io::printfn("%d", *copy.get());
	};
}
