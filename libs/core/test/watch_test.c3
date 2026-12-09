// A folder for each test and an entity that logs the changes it gets; a module of its own, since every function of a
// @test module is a test.
module qbui::watch_test_support;
import qbui, qbui::entity, std::io, std::io::path, std::thread, std::time, libc;

struct Seen {
	DString log; // a line per change: "CREATED a.txt", "RENAMED b.txt from a.txt"
	String dir; // what a click on its box watches
}

fn void Seen.start(&self, Cx* cx) => (void)cx.watch_path(self.dir, &Seen.changed, debounce: 20 * time::MS);

fn void Seen.render(&self, Cx* cx) {
	cx.box({ .w = 10, .h = 10 }, cx.on_click(&Seen.start));
}

fn void Seen.changed(&self, Cx* cx, FileChange change) {
	@pool() {
		self.log.appendf("%s %s", change.kind, change.path.file_tbasename() ?? "?");
		if (change.kind == RENAMED) self.log.appendf(" from %s", change.old_path.file_tbasename() ?? "?");
		self.log.append("\n");
	};
}

fn void Seen.free(&self) => self.log.free();

// The log grows in the heap: an empty DString would take the temp allocator of the handler's @pool.
fn Seen new_seen() {
	Seen s;
	s.log.init(mem);
	return s;
}

alias SeenHandle = entity::Handle{Seen};

// A new empty folder under the system's temporary one, in the heap; `remove` deletes it.
fn String new_folder(String name) {
	@pool() {
		path::Path tmp = path::temp_directory(tmem)!!;
		String dir = tmp.tappend(string::tformat("qbui_%s_%d", name, (long)clock::now()))!!;
		(void)path::mkdir(dir, recursive: true)!!;
		return dir.copy(mem);
	};
}

fn void remove(String dir) {
	@pool() {
		(void)path::rmtree(path::tnew(dir)!!);
	};
	dir.free(mem);
}

fn void write(String dir, String name, String text) {
	@pool() {
		file::save(dir.tconcat("/").tconcat(name), text)!!;
	};
}

fn void rename(String dir, String from, String to) {
	@pool() {
		test::eq(libc::rename(dir.tconcat("/").tconcat(from)
			.zstr_tcopy(), dir.tconcat("/").tconcat(to).zstr_tcopy()), 0);
	};
}

fn void delete(String dir, String name) {
	@pool() {
		file::delete(dir.tconcat("/").tconcat(name))!!;
	};
}

fn bool logged(App* app, SeenHandle h, String line) => h.get(app)!!.log.str_view().contains(line);

// Frame until `line` was logged, or about five seconds passed.
fn bool wait_for(App* app, SeenHandle h, String line) {
	for (int i = 0; i < 500 && !logged(app, h, line); i++) {
		thread::sleep_ms(10);
		if (app.needs_frame()) app.frame();
	}
	return logged(app, h, line);
}

// Frame for `ms` milliseconds.
fn void run_for(App* app, int ms) {
	for (int i = 0; i < ms / 10; i++) {
		thread::sleep_ms(10);
		if (app.needs_frame()) app.frame();
	}
}

module qbui::watch_test @test;
import qbui, qbui::entity, qbui::watch_test_support, std::time, std::io, std::io::path;

const Duration DEBOUNCE = 20 * time::MS;

fn void a_file_created_changed_and_removed_in_a_watched_folder_is_reported() {
	App app;
	app.init(mem);
	defer app.free();
	String dir = watch_test_support::new_folder("watch_folder");
	defer watch_test_support::remove(dir);
	SeenHandle h = entity::create(&app, watch_test_support::new_seen());
	h.watch_path(&app, dir, &Seen.changed, debounce: DEBOUNCE)!!;

	watch_test_support::write(dir, "a.txt", "one");
	test::@check(watch_test_support::wait_for(&app, h, "CREATED a.txt"), "%s", h.get(&app)!!.log);
	watch_test_support::write(dir, "a.txt", "one and two");
	test::@check(watch_test_support::wait_for(&app, h, "MODIFIED a.txt"), "%s", h.get(&app)!!.log);
	watch_test_support::delete(dir, "a.txt");
	test::@check(watch_test_support::wait_for(&app, h, "REMOVED a.txt"), "%s", h.get(&app)!!.log);
}

fn void a_renamed_file_is_reported_with_its_old_path() {
	App app;
	app.init(mem);
	defer app.free();
	String dir = watch_test_support::new_folder("watch_rename");
	defer watch_test_support::remove(dir);
	watch_test_support::write(dir, "a.txt", "one");
	SeenHandle h = entity::create(&app, watch_test_support::new_seen());
	h.watch_path(&app, dir, &Seen.changed, debounce: DEBOUNCE)!!;

	watch_test_support::rename(dir, "a.txt", "b.txt");
	// Windows gives no inode to pair them: there it is a removal and a creation
	String expected = env::WIN32 ? "CREATED b.txt" : "RENAMED b.txt from a.txt";
	test::@check(watch_test_support::wait_for(&app, h, expected), "%s", h.get(&app)!!.log);
}

fn void a_watched_file_replaced_as_editors_save_it_is_modified() {
	// Windows' C rename does not replace a file
	if (env::WIN32) return;
	App app;
	app.init(mem);
	defer app.free();
	String dir = watch_test_support::new_folder("watch_file");
	defer watch_test_support::remove(dir);
	watch_test_support::write(dir, "settings.json", "{}");
	SeenHandle h = entity::create(&app, watch_test_support::new_seen());
	@pool() {
		h.watch_path(&app, dir.tconcat("/settings.json"), &Seen.changed, debounce: DEBOUNCE)!!;
	};

	for (int i = 0; i < 2; i++) {
		String line = i ? "MODIFIED settings.json\nMODIFIED settings.json" : "MODIFIED settings.json";
		watch_test_support::write(dir, "settings.json.tmp", i ? "{ \"b\": 2 }" : "{ \"a\": 1 }");
		watch_test_support::rename(dir, "settings.json.tmp", "settings.json");
		test::@check(watch_test_support::wait_for(&app, h, line), "%s", h.get(&app)!!.log);
	}
	watch_test_support::write(dir, "other.txt", "not watched");
	watch_test_support::run_for(&app, 200);
	test::@check(!watch_test_support::logged(&app, h, "other.txt"), "%s", h.get(&app)!!.log);
	test::@check(!watch_test_support::logged(&app, h, "tmp"), "%s", h.get(&app)!!.log);
}

fn void a_recursive_watch_reports_changes_in_folders_below() {
	App app;
	app.init(mem);
	defer app.free();
	String dir = watch_test_support::new_folder("watch_tree");
	defer watch_test_support::remove(dir);
	SeenHandle h = entity::create(&app, watch_test_support::new_seen());
	h.watch_path(&app, dir, &Seen.changed, recursive: true, debounce: DEBOUNCE)!!;

	@pool() {
		(void)path::mkdir(dir.tconcat("/sub"))!!;
	};
	test::@check(watch_test_support::wait_for(&app, h, "CREATED sub"), "%s", h.get(&app)!!.log);
	watch_test_support::write(dir, "sub/b.txt", "below");
	test::@check(watch_test_support::wait_for(&app, h, "CREATED b.txt"), "%s", h.get(&app)!!.log);
}

fn void a_handler_watches_for_its_own_entity() {
	App app;
	app.init(mem);
	defer app.free();
	String dir = watch_test_support::new_folder("watch_cx");
	defer watch_test_support::remove(dir);
	Seen seen = watch_test_support::new_seen();
	seen.dir = dir;
	SeenHandle h = entity::create(&app, seen);
	app.set_root(h);
	app.step();

	app.click(5, 5);
	test::eq(app.watches.len(), 1);
	watch_test_support::write(dir, "a.txt", "one");
	test::@check(watch_test_support::wait_for(&app, h, "CREATED a.txt"), "%s", h.get(&app)!!.log);
}

fn void unwatch_stops_the_changes() {
	App app;
	app.init(mem);
	defer app.free();
	String dir = watch_test_support::new_folder("watch_stop");
	defer watch_test_support::remove(dir);
	SeenHandle h = entity::create(&app, watch_test_support::new_seen());
	WatchId id = h.watch_path(&app, dir, &Seen.changed, debounce: DEBOUNCE)!!;

	app.unwatch_path(id);
	watch_test_support::write(dir, "a.txt", "one");
	watch_test_support::run_for(&app, 300);
	test::eq(h.get(&app)!!.log.len(), 0);
	test::eq(app.watches.len(), 0);
}

fn void the_watch_of_a_released_entity_stops() {
	App app;
	app.init(mem);
	defer app.free();
	String dir = watch_test_support::new_folder("watch_released");
	defer watch_test_support::remove(dir);
	SeenHandle h = entity::create(&app, watch_test_support::new_seen());
	h.watch_path(&app, dir, &Seen.changed, debounce: DEBOUNCE)!!;

	h.release(&app)!!;
	app.frame();
	test::eq(app.watches.len(), 0);
}

fn void watching_a_missing_folder_fails() {
	App app;
	app.init(mem);
	defer app.free();
	SeenHandle h = entity::create(&app, watch_test_support::new_seen());
	test::@check(!@ok(h.watch_path(&app, "/no/such/folder/settings.json", &Seen.changed)));
	test::eq(app.watches.len(), 0);
}
