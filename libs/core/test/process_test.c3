// An entity that logs what its programs write; a module of its own, since every function of a @test module is a test.
module qbui::process_test_support;
import qbui, qbui::entity, std::io, std::thread;

struct Runner {
	DString log; // a line per output: "STDOUT hello", "STDERR oops", "EXITED 3"
}

fn void Runner.output(&self, Cx* cx, ProcessOutput output) {
	if (output.kind == EXITED) {
		self.log.appendf("EXITED %d\n", output.exit_code);
	} else {
		self.log.appendf("%s %s\n", output.kind, output.text);
	}
}

fn void Runner.free(&self) => self.log.free();

// The log grows in the heap: an empty DString would take the temp allocator of the handler's @pool.
fn Runner new_runner() {
	Runner r;
	r.log.init(mem);
	return r;
}

alias RunnerHandle = entity::Handle{Runner};

fn bool logged(App* app, RunnerHandle h, String line) => h.get(app)!!.log.str_view().contains(line);

// Frame until `line` was logged, or about five seconds passed.
fn bool wait_for(App* app, RunnerHandle h, String line) {
	for (int i = 0; i < 500 && !logged(app, h, line); i++) {
		thread::sleep_ms(10);
		if (app.needs_frame()) app.frame();
	}
	return logged(app, h, line);
}

module qbui::process_test @test;
import qbui, qbui::entity, qbui::process_test_support, std::time, std::io, std::io::path, std::thread;

fn void lines_of_both_streams_come_before_the_exit_code() {
	App app;
	app.init(mem);
	defer app.free();
	RunnerHandle h = entity::create(&app, process_test_support::new_runner());
	@pool() {
		String[] args = env::WIN32 ? (String[]) { "cmd", "/c", "echo one& echo two& echo oops 1>&2& exit /b 3" }
			: (String[]) { "sh", "-c", "echo one; echo two; echo oops >&2; exit 3" };
		h.run_process(&app, { .args = args }, &Runner.output)!!;
	};

	test::@check(process_test_support::wait_for(&app, h, "EXITED 3"), "%s", h.get(&app)!!.log);
	String log = h.get(&app)!!.log.str_view();
	test::@check(log.contains("STDOUT one\nSTDOUT two\n"), "%s", log);
	test::@check(log.contains("STDERR oops"), "%s", log);
	test::@check(log.ends_with("EXITED 3\n"), "%s", log);
	test::eq(app.processes.len(), 0);
}

fn void a_program_runs_in_its_folder_with_added_variables() {
	App app;
	app.init(mem);
	defer app.free();
	RunnerHandle h = entity::create(&app, process_test_support::new_runner());
	@pool() {
		path::Path tmp = path::temp_directory(tmem)!!;
		String[] args = env::WIN32 ? (String[]) { "cmd", "/c", "cd& echo %QBUI_TEST%" }
			: (String[]) { "sh", "-c", "pwd; echo $QBUI_TEST" };
		h.run_process(&app, { .args = args, .cwd = (String)tmp, .env = { "QBUI_TEST=hello" } }, &Runner.output)!!;
		test::@check(process_test_support::wait_for(&app, h, "EXITED 0"), "%s", h.get(&app)!!.log);
		String log = h.get(&app)!!.log.str_view();
		test::@check(log.contains("STDOUT hello"), "%s", log);
		// the temporary folder may be reached through a link, as /var is on macOS
		test::@check(log.contains(((String)tmp).file_tbasename()!!), "%s in %s", ((String)tmp).file_tbasename()!!, log);
	};
}

fn void standard_input_reaches_the_program() {
	App app;
	app.init(mem);
	defer app.free();
	RunnerHandle h = entity::create(&app, process_test_support::new_runner());
	ProcessId id;
	@pool() {
		String[] args = env::WIN32 ? (String[]) { "cmd", "/c", "more" } : (String[]) { "cat" };
		id = h.run_process(&app, { .args = args }, &Runner.output)!!;
	};
	app.write_process(id, "ping\n")!!;
	app.close_process_input(id);
	test::@check(process_test_support::wait_for(&app, h, "EXITED 0"), "%s", h.get(&app)!!.log);
	test::@check(process_test_support::logged(&app, h, "STDOUT ping"), "%s", h.get(&app)!!.log);
}

fn void releasing_the_entity_kills_its_program() {
	App app;
	app.init(mem);
	defer app.free();
	RunnerHandle h = entity::create(&app, process_test_support::new_runner());
	@pool() {
		String[] args = env::WIN32 ? (String[]) { "cmd", "/c", "echo started& ping -n 30 127.0.0.1 > nul" }
			: (String[]) { "sh", "-c", "echo started; sleep 30" };
		h.run_process(&app, { .args = args }, &Runner.output)!!;
	};
	test::@check(process_test_support::wait_for(&app, h, "STDOUT started"), "%s", h.get(&app)!!.log);

	Clock started = clock::now();
	h.release(&app)!!;
	for (int i = 0; i < 500 && app.processes.len(); i++) {
		thread::sleep_ms(10);
		if (app.needs_frame()) app.frame();
	}
	test::eq(app.processes.len(), 0);
	test::@check(started.mark().to_duration() < 10 * time::SEC, "the program was not killed");
}

fn void ending_a_program_delivers_nothing_more_and_does_not_wait() {
	App app;
	app.init(mem);
	defer app.free();
	RunnerHandle h = entity::create(&app, process_test_support::new_runner());
	ProcessId id;
	@pool() {
		String[] args = env::WIN32 ? (String[]) { "cmd", "/c", "ping -n 30 127.0.0.1 > nul" }
			: (String[]) { "sh", "-c", "sleep 30" };
		id = h.run_process(&app, { .args = args }, &Runner.output)!!;
	};

	Clock started = clock::now();
	app.end_process(id, 5 * time::SEC);
	test::@check(started.mark().to_duration() < 1 * time::SEC, "end_process waited for the grace");
	test::@check(!@ok(app.write_process(id, "x")), "an ended program took input");
	app.frame();
	test::eq(h.get(&app)!!.log.len(), 0);
	app.free(); // kills it without waiting for the grace
	test::@check(started.mark().to_duration() < 4 * time::SEC, "free waited for the grace");
	app = { };
	app.init(mem); // for the deferred free
}

fn void a_program_that_cannot_start_fails() {
	App app;
	app.init(mem);
	defer app.free();
	RunnerHandle h = entity::create(&app, process_test_support::new_runner());
	@pool() {
		test::@check(!@ok(h.run_process(&app, { .args = { "qbui-no-such-program" } }, &Runner.output)));
	};
	test::eq(app.processes.len(), 0);
}
