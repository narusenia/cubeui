// File watching: each watch runs a Watcher on a thread of its own, which waits for the system to report changes;
// the App hands what it reports to a method of the watching entity, one message per change, at the next frame.
module qbui;
import qbui::entity, qbui::fswatch, qbui::logging, std::thread, std::time, std::collections::list, std::core::mem::allocators;

<* How a watched file or folder changed: CREATED, MODIFIED, REMOVED or RENAMED. *>
alias FileChangeKind = fswatch::ChangeKind;

<*
 One change under a watched path, as a watch's method gets it: `kind`, `path`, `old_path` for a rename and `is_dir`.
 Its paths live until the method returns.
*>
alias FileChange = fswatch::Change;

<* Names a watch for `unwatch_path`; 0 is no watch. *>
typedef WatchId = ulong;

<* How long a watch waits for a burst of changes to settle before it reports them, unless it is given another. *>
const Duration WATCH_DEBOUNCE = 100 * time::MS;

<* A running watch: its watcher, the thread that waits on it, and the method that gets its changes. *>
struct Watch {
	WatchId id;
	App* app;
	fswatch::Watcher* watcher;
	Thread thread;
	EventHandler handler; // its method is in the App's allocator
	List{FileChange} pending; // reported, not yet queued; under App.task_lock; in the C heap, as the watcher's are
}

<*
 Start watching `path` for `handler`, whose method is in the App's allocator; `Handle.watch_path` calls it. Fails, after
 logging why, when neither the path nor its folder exists or no thread can be started; the method is then freed.
*>
fn WatchId? App.add_watch(&self, String path, EventHandler handler, bool recursive, Duration debounce) {
	fswatch::Watcher*? watcher = fswatch::open(path, recursive, debounce);
	if (catch err = watcher) {
		logging::error("cannot watch %s: %s", path, err);
		alloc::free(self.allocator, handler.method);
		return err~;
	}
	if (!watcher.native) logging::warn(
		"no file notifier for %s; scanning it every %d ms",
		path,
		fswatch::POLL_INTERVAL.to_ms()
	);

	Watch* w = alloc::new(
		self.allocator,
		Watch,
		{ .id = ++self.last_watch, .app = self, .watcher = watcher, .handler = handler }
	);
	w.pending.init(&allocators::LIBC_ALLOCATOR);
	if (catch err = w.thread.create(&watch_thread, w)) {
		logging::error("cannot start the thread watching %s: %s", path, err);
		watcher.free();
		alloc::free(self.allocator, handler.method);
		alloc::free(self.allocator, w);
		return err~;
	}
	self.watches.push(w);
	return w.id;
}

const sz WATCH_TEMP_SIZE @private = 64 * 1024;

// Wait for changes and hand them to the App until the watch stops.
fn int watch_thread(void* arg) @private {
	Watch* w = arg;
	// scans use the temp allocator, which a new thread does not have
	@pool_init(&allocators::LIBC_ALLOCATOR, WATCH_TEMP_SIZE) {
		List{FileChange} found;
		found.init(&allocators::LIBC_ALLOCATOR);
		while (w.watcher.next(&found)) {
			w.app.task_lock.@in_lock() {
				w.pending.add_all(&found);
				if (w.app.platform) w.app.platform.wake();
			};
			found.clear(); // the paths now belong to pending
		}
		found.free();
	};
	return 0;
}

<* Stop the watch `id` and drop what it reported that was not delivered yet; one already stopped is ignored. *>
fn void App.unwatch_path(&self, WatchId id) {
	foreach (i, w : self.watches) {
		if (w.id != id) continue;
		self.watches.remove_at(i);
		end_watch(self, w);
		return;
	}
}

<*
 Watch `path` for the entity of this context, as `entity::current{T}(cx).watch_path(cx, ...)` does:
 `self.settings_watch = cx.watch_path(dir, &Workspace.settings_changed)!`. Returns the watch, for `unwatch_path`.
 @require self.app.entities.slots[self.entity].value.type == $Typefrom($Typeof(method)::params[0].type.inner)::typeid : "the method is not of this context's entity"
 @require (long)debounce >= 0
*>
macro WatchId? Cx.watch_path(&self, String path, method, bool recursive = false, Duration debounce = WATCH_DEBOUNCE) {
	entity::Handle{$Typefrom($Typeof(method)::params[0].type.inner)} me = entity::current(self);
	return me.watch_path(self, path, method, recursive, debounce);
}

<* Stop the watch `id`; one already stopped is ignored. *>
fn void Cx.unwatch_path(&self, WatchId id) => self.app.unwatch_path(id);

fn void end_watch(App* app, Watch* w) @private {
	w.watcher.stop();
	(void)w.thread.join();
	w.watcher.free();
	fswatch::free_changes(&w.pending);
	w.pending.free();
	alloc::free(app.allocator, w.handler.method);
	alloc::free(app.allocator, w);
}

<* Stop every watch; part of `App.free`. *>
fn void end_watches(App* self) @private {
	foreach (w : self.watches) end_watch(self, w);
	self.watches.free();
}

<* Whether a watch reported changes that wait for the next frame. *>
fn bool watch_pending(App* self) @private {
	bool pending;
	self.task_lock.@in_lock() {
		foreach (w : self.watches) if (w.pending.len()) pending = true;
	};
	return pending;
}

<* Queue a message for each change the watches reported, and stop the watches of released entities. *>
fn void collect_watches(App* self) @private {
	@pool() {
		List{WatchId} ended;
		ended.tinit();
		self.task_lock.@in_lock() {
			foreach (w : self.watches) {
				EventHandler* h = &w.handler;
				if (!@ok(self.entities.slot(h.index, h.generation, h.type))) ended.push(w.id);
				foreach (change : w.pending) {
					FileChange copy = change;
					copy.path = change.path.copy(&self.message_arena);
					copy.old_path = change.old_path.copy(&self.message_arena);
					self.messages.push(h.envelope(&self.message_arena, &copy));
				}
				fswatch::free_changes(&w.pending);
			}
		};
		// after the lock: a watch's thread takes it to report, so joining under it would wait forever
		foreach (id : ended) self.unwatch_path(id);
	};
}
