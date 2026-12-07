// Watching a file or a folder without the App: a Watcher waits until the system reports a change under the watched
// folder (FSEvents on macOS, inotify on Linux, change notifications on Windows; elsewhere a poll), lets a burst of
// changes settle for the debounce, then compares a new scan of the folder with the last one. The notifier only wakes
// the watcher, so what changed and how is the same on every system, and a file replaced by a rename, as editors save,
// shows as modified. The App runs each Watcher on a thread of its own.
module qbui::fswatch;
import std::io, std::io::path, std::thread, std::time, std::math, std::sort, std::collections::list;
import std::core::mem::allocators, libc;

<* How a watched file or folder changed. *>
enum ChangeKind {
	CREATED,
	MODIFIED,
	REMOVED,
	RENAMED,
}

<*
 One change under a watched path. `path` is the watched folder joined with the entry's path below it, or the watched
 file itself; `old_path` is where a RENAMED entry was before, else empty. Folders are reported created, removed and
 renamed, not modified.
*>
struct Change {
	ChangeKind kind;
	String path;
	String old_path;
	bool is_dir;
}

<* How often a watch scans again where the system has no notifier for it. *>
const Duration POLL_INTERVAL = 500 * time::MS;

// a burst of changes that does not settle is reported after this many debounce periods
const int MAX_SETTLE @private = 10;

const String SEPARATOR @private = env::WIN32 ? "\\" : "/";

struct Stamp @private {
	long size;
	long modified; // nanoseconds
	ulong inode; // 0 where the system gives none
	bool is_dir;
	bool is_link;
}

struct Entry @private {
	String rel; // below the watched folder; empty for a watched file
	Stamp stamp;
}

enum Wake @private {
	CHANGED,
	TIMEOUT,
	STOPPED,
}

<*
 Watches one file or folder: `open` makes it, `next` waits for changes, `stop` ends a waiting `next` from another
 thread, and `free` frees it once `next` returned. Its memory is from the C heap, so any thread may free it.
*>
struct Watcher {
	String path; // as given
	String dir; // the folder the notifier watches: `path`, or the folder of a watched file
	bool is_file;
	bool recursive;
	Duration debounce;
	List{Entry} entries; // the last scan, sorted by rel
	bool native; // a system notifier wakes it; else it polls
	Mutex lock;
	ConditionVariable woken;
	bool changed; // under lock: the notifier saw a change
	bool stopping; // under lock
	void* stream; // macOS: the FSEventStream
	void* queue; // macOS: the dispatch queue of its callbacks
	CInt inotify; // Linux
	CInt[2] stop_pipe; // Linux: a byte written to [1] ends a wait
	void* change; // Windows: the change notification handle
	void* stop_event; // Windows: set to end a wait
}

macro Allocator heap() @private => &allocators::LIBC_ALLOCATOR;

<*
 Start watching `path`, a file or a folder; a file need not exist yet, but its folder must. `recursive` watches the
 folders below a watched folder too. Fails with io::FILE_NOT_FOUND when neither exists.
 @require (long)debounce >= 0
*>
fn Watcher*? open(String path, bool recursive, Duration debounce) {
	bool is_file = !file::is_dir(path);
	String dir = path;
	if (is_file) dir = path.path_dirname(heap()) ?? "";
	if (!dir.len) dir = ".";
	if (!file::is_dir(dir)) {
		if (is_file) dir.free(heap());
		return io::FILE_NOT_FOUND~;
	}
	if (!is_file) dir = dir.copy(heap());

	Watcher* self = alloc::new(
		heap(),
		Watcher,
		{
			.path = path.copy(heap()),
			.dir = dir,
			.is_file = is_file,
			.recursive = recursive && !is_file,
			.debounce = debounce,
		}
	);
	self.entries.init(heap());
	self.lock.init()!!;
	self.woken.init()!!;
	// the notifier starts before the first scan, so nothing changed in between is missed
	self.native = native_open(self);
	scan(self, &self.entries);
	return self;
}

<*
 Wait until changes are seen and append them to `out`; their paths are from the C heap (`free_changes`). Returns false,
 adding nothing, once `stop` was called. Scans use the temp allocator: a new thread starts one with `@pool_init`.
*>
fn bool Watcher.next(&self, List{Change}* out) {
	while (true) {
		if (wait(self, self.native ? -1 : (long)POLL_INTERVAL) == STOPPED) return false;
		for (int i = 0; i < MAX_SETTLE; i++) {
			Wake wake = wait(self, (long)self.debounce);
			if (wake == STOPPED) return false;
			if (wake == TIMEOUT) break;
		}

		List{Entry} fresh;
		fresh.init(heap());
		scan(self, &fresh);
		compare(self, &fresh, out);
		free_entries(&self.entries);
		self.entries = fresh;
		if (out.len()) return true;
	}
}

<* Make a waiting or later `next` return false; any thread may call it. *>
fn void Watcher.stop(&self) {
	self.lock.@in_lock() {
		self.stopping = true;
		(void)self.woken.signal();
	};
	if (self.native) native_stop(self);
}

<* Free the watcher once the thread that called `next` is done with it. *>
fn void Watcher.free(&self) {
	if (self.native) native_close(self);
	free_entries(&self.entries);
	self.path.free(heap());
	self.dir.free(heap());
	self.woken.destroy();
	self.lock.destroy();
	alloc::free(heap(), self);
}

<* Free the paths of `changes` and empty it. *>
fn void free_changes(List{Change}* changes) {
	foreach (c : changes) {
		c.path.free(changes.allocator);
		if (c.old_path.len) c.old_path.free(changes.allocator);
	}
	changes.clear();
}

fn void free_entries(List{Entry}* entries) @private {
	foreach (e : entries) if (e.rel.len) e.rel.free(heap());
	entries.free();
}

// Wait up to `us` microseconds (-1: until something happens) for the notifier or `stop`.
fn Wake wait(Watcher* self, long us) @private {
	if (self.native) {
		$if env::LINUX:
			return linux_wait(self, us);
		$endif
		$if env::WIN32:
			return windows_wait(self, us);
		$endif
	}
	// a spurious wake reads as a timeout, which at worst scans once more
	Wake wake = TIMEOUT;
	self.lock.@in_lock() {
		if (!self.changed && !self.stopping) {
			if (us < 0) {
				(void)self.woken.wait(&self.lock);
			} else {
				(void)self.woken.wait_timeout(&self.lock, (Duration)us);
			}
		}
		if (self.stopping) {
			wake = STOPPED;
		} else if (self.changed) {
			wake = CHANGED;
		}
		self.changed = false;
	};
	return wake;
}

// Wake a waiting watcher for a change; the macOS notifier calls it from its own thread.
fn void notify(Watcher* self) @private {
	self.lock.@in_lock() {
		self.changed = true;
		(void)self.woken.signal();
	};
}

// Scan the watched file, or the entries of the watched folder, into `out`, sorted by path.
fn void scan(Watcher* self, List{Entry}* out) @private {
	if (self.is_file) {
		Stamp? stamp = stamp_of(self.path);
		if (try stamp) out.push({ "", stamp });
		return;
	}
	walk(self, out, "");
	sort::quicksort(out, fn int (Entry a, Entry b) => a.rel.compare_to(b.rel));
}

fn void walk(Watcher* self, List{Entry}* out, String rel) @private {
	@pool() {
		String dir = rel.len ? self.path.tconcat(SEPARATOR).tconcat(rel) : self.path;
		path::Path? at = path::tnew(dir);
		if (catch at) return;
		PathList? names = path::ls(tmem, at);
		if (catch names) return; // removed while scanning: the next scan sees it
		foreach (name : names) {
			String child = rel.len ? rel.tconcat(SEPARATOR).tconcat(name) : (String)name;
			String full = self.path.tconcat(SEPARATOR).tconcat(child);
			Stamp? stamp = stamp_of(full);
			if (catch stamp) continue;
			out.push({ child.copy(heap()), stamp });
			// a link to a folder is not followed, so links cannot loop
			if (!stamp.is_dir || stamp.is_link || !self.recursive) continue;
			$if env::LINUX:
				if (self.native) linux_add(self, full);
			$endif
			walk(self, out, child);
		}
	};
}

// What the system says of the file at `full`, following a link for its size and time.
fn Stamp? stamp_of(String full) @private {
	$if env::WIN32:
		return windows_stamp(full);
	$else
		libc::Stat st;
		bool is_link;
		@pool() {
			ZString z = full.zstr_tcopy();
			if (libc::lstat(z, &st) != 0) return io::FILE_NOT_FOUND~;
			if (libc_S_ISTYPE(st.st_mode, libc::S_IFLNK)) {
				is_link = true;
				(void)libc::stat(z, &st); // a dangling link keeps what lstat said
			}
		};
		$if env::DARWIN:
			long modified = (long)st.st_mtimespec.s * 1_000_000_000 + (long)st.st_mtimespec.ns;
		$else
			long modified = (long)st.st_mtime * 1_000_000_000 + (long)st.st_mtime_nsec;
		$endif
		return {
			.size = (long)st.st_size,
			.modified = modified,
			.inode = (ulong)st.st_ino,
			.is_dir = libc_S_ISTYPE(st.st_mode, libc::S_IFDIR),
			.is_link = is_link,
		};
	$endif
}

fn bool differs(Stamp a, Stamp b) @private {
	if (a.is_dir != b.is_dir) return true;
	if (b.is_dir) return false; // a folder's time changes with its entries, which are reported themselves
	return a.size != b.size || a.modified != b.modified || a.inode != b.inode;
}

// Append to `out` what changed from the last scan to `fresh`: modified, then removed or renamed, then created. A
// removed entry and a created one with the same inode are one rename.
fn void compare(Watcher* self, List{Entry}* fresh, List{Change}* out) @private {
	@pool() {
		List{Entry} removed;
		List{Entry} created;
		removed.tinit();
		created.tinit();
		List{Entry}* old = &self.entries;
		sz i;
		sz j;
		while (i < old.len() || j < fresh.len()) {
			int order = i == old.len() ? 1 : (j == fresh.len() ? -1 : old.get(i).rel.compare_to(fresh.get(j).rel));
			if (order < 0) {
				removed.push(old.get(i++));
			} else if (order > 0) {
				created.push(fresh.get(j++));
			} else {
				if (differs(old.get(i).stamp, fresh.get(j).stamp)) add(self, out, MODIFIED, fresh.get(j), "");
				i++;
				j++;
			}
		}

		foreach (r : removed) {
			sz? at = find_inode(&created, r.stamp);
			if (catch at) {
				add(self, out, REMOVED, r, "");
				continue;
			}
			add(self, out, RENAMED, created[at], r.rel);
			created.remove_at(at);
		}
		foreach (c : created) add(self, out, CREATED, c, "");
	};
}

fn sz? find_inode(List{Entry}* entries, Stamp stamp) @private {
	if (!stamp.inode) return NOT_FOUND~;
	foreach (i, e : entries) if (e.stamp.inode == stamp.inode && e.stamp.is_dir == stamp.is_dir) return i;
	return NOT_FOUND~;
}

fn void add(Watcher* self, List{Change}* out, ChangeKind kind, Entry e, String old_rel) @private {
	out.push(
		{
			.kind = kind,
			.path = full_path(self, e.rel),
			.old_path = kind == RENAMED ? full_path(self, old_rel) : "",
			.is_dir = e.stamp.is_dir,
		}
	);
}

fn String full_path(Watcher* self, String rel) @private {
	if (!rel.len) return self.path.copy(heap());
	@pool() {
		return self.path.tconcat(SEPARATOR).tconcat(rel).copy(heap());
	};
}

fn bool native_open(Watcher* self) @private {
	$switch:
		$case env::DARWIN:
			return darwin_open(self);
		$case env::LINUX:
			return linux_open(self);
		$case env::WIN32:
			return windows_open(self);
		$default:
			return false;
	$endswitch
}

fn void native_stop(Watcher* self) @private {
	$if env::LINUX:
		char byte;
		(void)libc::write(self.stop_pipe[1], &byte, 1);
	$endif
	$if env::WIN32:
		windows_stop(self);
	$endif
}

fn void native_close(Watcher* self) @private {
	$switch:
		$case env::DARWIN:
			darwin_close(self);
		$case env::LINUX:
			linux_close(self);
		$case env::WIN32:
			windows_close(self);
	$endswitch
}

// FSEvents (CoreServices/FSEvents.h) and libdispatch (dispatch/dispatch.h).
module qbui::fswatch @feat(DARWIN) @link("CoreServices.framework");
import std::os::darwin::cf;

alias FSEventStreamCallback @private = fn void(
	void* stream,
	void* info,
	sz count,
	void* paths,
	uint* flags,
	ulong* ids
);
alias DispatchFn @private = fn void(void* context);

struct FSEventStreamContext @private {
	sz version;
	void* info;
	void* retain;
	void* release;
	void* copy_description;
}

const ulong EVENT_ID_SINCE_NOW @private = ulong::max;
const uint CREATE_FLAG_NO_DEFER @private = 0x02;
const uint UTF8 @private = 0x08000100;

extern void* type_array_callbacks @cname("kCFTypeArrayCallBacks");
extern fn void* fs_event_stream_create(
	void* allocator,
	FSEventStreamCallback callback,
	FSEventStreamContext* context,
	CFArrayRef paths,
	ulong since,
	double latency,
	uint flags
) @cname("FSEventStreamCreate");
extern fn void fs_event_stream_set_dispatch_queue(void* stream, void* queue) @cname("FSEventStreamSetDispatchQueue");
extern fn bool fs_event_stream_start(void* stream) @cname("FSEventStreamStart");
extern fn void fs_event_stream_stop(void* stream) @cname("FSEventStreamStop");
extern fn void fs_event_stream_invalidate(void* stream) @cname("FSEventStreamInvalidate");
extern fn void fs_event_stream_release(void* stream) @cname("FSEventStreamRelease");
extern fn void* dispatch_queue_create(ZString label, void* attributes);
extern fn void dispatch_sync_f(void* queue, void* context, DispatchFn work);
extern fn void dispatch_release(void* object);

fn void darwin_changed(void* stream, void* info, sz count, void* paths, uint* flags, ulong* ids) @private {
	notify((Watcher*)info);
}

fn void darwin_drained(void* context) @private {
}

fn bool darwin_open(Watcher* self) @private {
	CFStringRef dir;
	@pool() {
		dir = cf::stringCreateWithCString(null, self.dir.zstr_tcopy(), UTF8);
	};
	if (!dir) return false;
	void*[1] values = { dir };
	CFArrayRef paths = cf::arrayCreate((CFAllocatorRef)null, &values, 1, (CFArrayCallBacksRef)&type_array_callbacks);
	dir.release();
	if (!paths) return false;

	FSEventStreamContext context = { .info = self };
	// the latency is 0: the watcher waits for the debounce itself
	self.stream = fs_event_stream_create(
		null,
		&darwin_changed,
		&context,
		paths,
		EVENT_ID_SINCE_NOW,
		0.0,
		CREATE_FLAG_NO_DEFER
	);
	paths.release();
	if (!self.stream) return false;
	self.queue = dispatch_queue_create("qbui.watch", null);
	fs_event_stream_set_dispatch_queue(self.stream, self.queue);
	if (fs_event_stream_start(self.stream)) return true;

	darwin_close(self);
	return false;
}

fn void darwin_close(Watcher* self) @private {
	fs_event_stream_stop(self.stream);
	fs_event_stream_invalidate(self.stream);
	fs_event_stream_release(self.stream);
	// a callback already queued runs before this returns, so it does not touch a freed watcher
	dispatch_sync_f(self.queue, null, &darwin_drained);
	dispatch_release(self.queue);
}

// inotify (sys/inotify.h) and poll (poll.h).
module qbui::fswatch @feat(LINUX);
import std::os::posix, std::math, libc;

struct PollFd @private {
	CInt fd;
	short events;
	short revents;
}

const CInt IN_NONBLOCK @private = 0o4000;
const CInt IN_CLOEXEC @private = 0o2000000;
// modify, attrib, close_write, moved_from, moved_to, create, delete, delete_self, move_self
const uint WATCH_MASK @private = 0x2 | 0x4 | 0x8 | 0x40 | 0x80 | 0x100 | 0x200 | 0x400 | 0x800;
const short POLLIN @private = 1;

extern fn CInt inotify_init1(CInt flags);
extern fn CInt inotify_add_watch(CInt fd, ZString path, uint mask);
extern fn CInt poll(PollFd* fds, ulong count, CInt timeout);

fn bool linux_open(Watcher* self) @private {
	self.inotify = inotify_init1(IN_NONBLOCK | IN_CLOEXEC);
	if (self.inotify < 0) return false;
	if (posix::pipe(&self.stop_pipe) != 0) {
		libc::close(self.inotify);
		return false;
	}
	bool added;
	@pool() {
		added = inotify_add_watch(self.inotify, self.dir.zstr_tcopy(), WATCH_MASK) >= 0;
	};
	if (added) return true;

	linux_close(self);
	return false;
}

// Watch the folder at `full` too; adding one already watched changes nothing.
fn void linux_add(Watcher* self, String full) @private {
	@pool() {
		(void)inotify_add_watch(self.inotify, full.zstr_tcopy(), WATCH_MASK);
	};
}

fn Wake linux_wait(Watcher* self, long us) @private {
	PollFd[2] fds = { { self.inotify, POLLIN, 0 }, { self.stop_pipe[0], POLLIN, 0 } };
	CInt ms = us < 0 ? -1 : (CInt)math::min((us + 999) / 1000, (long)int::max);
	CInt n = poll(&fds, 2, ms);
	// the stop byte is never read, so every later wait returns STOPPED too
	if (fds[1].revents) return STOPPED;
	if (n <= 0) return TIMEOUT;

	char[4096] events;
	while (libc::read(self.inotify, &events, events.len) > 0) {
	}
	return CHANGED;
}

fn void linux_close(Watcher* self) @private {
	libc::close(self.inotify);
	libc::close(self.stop_pipe[0]);
	libc::close(self.stop_pipe[1]);
}

// FindFirstChangeNotificationW (fileapi.h) and CreateEventW (synchapi.h).
module qbui::fswatch @feat(WIN32);
import std::os::win32, std::io, std::math;

// file name, folder name, size, last write
const Win32_DWORD CHANGE_FILTER @private = 0x1 | 0x2 | 0x8 | 0x10;
const Win32_DWORD WAIT_FOREVER @private = 0xFFFFFFFF;

extern fn Win32_HANDLE find_first_change_notification(
	Win32_LPCWSTR path,
	Win32_BOOL subtree,
	Win32_DWORD filter
) @cname("FindFirstChangeNotificationW");
extern fn Win32_BOOL find_next_change_notification(Win32_HANDLE handle) @cname("FindNextChangeNotification");
extern fn Win32_BOOL find_close_change_notification(Win32_HANDLE handle) @cname("FindCloseChangeNotification");
extern fn Win32_HANDLE create_event(
	void* attributes,
	Win32_BOOL manual_reset,
	Win32_BOOL initial,
	Win32_LPCWSTR name
) @cname("CreateEventW");

fn bool windows_open(Watcher* self) @private {
	@pool() {
		WString? dir = self.dir.to_temp_wstring();
		if (catch dir) return false;
		self.change = find_first_change_notification(dir, (Win32_BOOL)self.recursive, CHANGE_FILTER);
	};
	if (self.change == win32::INVALID_HANDLE_VALUE) return false;
	self.stop_event = create_event(null, 1, 0, null);
	if (self.stop_event) return true;

	(void)find_close_change_notification(self.change);
	return false;
}

fn Wake windows_wait(Watcher* self, long us) @private {
	Win32_HANDLE[2] handles = { self.change, self.stop_event };
	Win32_DWORD ms = us < 0 ? WAIT_FOREVER : (Win32_DWORD)math::min((us + 999) / 1000, (long)WAIT_FOREVER - 1);
	Win32_DWORD got = win32::waitForMultipleObjects(2, &handles, 0, ms);
	if (got == 1) return STOPPED;
	if (got != 0) return TIMEOUT;

	(void)find_next_change_notification(self.change);
	return CHANGED;
}

fn Stamp? windows_stamp(String full) @private {
	Win32_FILE_ATTRIBUTE_DATA data;
	@pool() {
		if (!win32::getFileAttributesExW(full.to_temp_wstring()!, STANDARD, &data)) return io::FILE_NOT_FOUND~;
	};
	Win32_FILETIME t = data.ftLastWriteTime;
	return {
		.size = (long)data.nFileSizeHigh << 32 | (long)data.nFileSizeLow,
		.modified = ((long)t.dwHighDateTime << 32 | (long)t.dwLowDateTime) * 100,
		.is_dir = (data.dwFileAttributes & win32::FILE_ATTRIBUTE_DIRECTORY) != 0,
		.is_link = (data.dwFileAttributes & win32::FILE_ATTRIBUTE_REPARSE_POINT) != 0,
	};
}

fn void windows_stop(Watcher* self) @private {
	(void)win32::setEvent(self.stop_event);
}

fn void windows_close(Watcher* self) @private {
	(void)find_close_change_notification(self.change);
	(void)win32::closeHandle(self.stop_event);
}
