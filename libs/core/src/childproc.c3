// Running a program without the App: a Child starts it with its arguments, folder and environment, and `next`, on a
// thread of the caller's, waits for its standard output and error and for its exit, all at once, so a full pipe never
// blocks it. `stop` ends a waiting `next` from another thread and ends the program, after a grace period if asked.
// The App runs each Child on a thread of its own.
module qbui::childproc;
import qbui::logging, std::io, std::os, std::thread, std::time, std::collections::list, std::core::mem::allocators, libc;

<* What a program wrote or did: a line of its standard output or error, or its exit. *>
enum OutputKind {
	STDOUT,
	STDERR,
	EXITED,
}

<*
 One output of a running program. `text` is a line without its line break, or, for a raw standard output, the bytes
 as read; it is empty for EXITED, whose `exit_code` is the program's status, or KILLED.
*>
struct Output {
	OutputKind kind;
	String text;
	int exit_code;
}

<* The exit code of a program ended by a signal, or that could not be waited for. *>
const int KILLED = -1;

// c3fmt off: c3fmt 0.3.4 does not know `excuse` and indents it
<* Faults of starting or writing to a program. *>
excuse START_FAILED, WRITE_FAILED;
// c3fmt on

const sz READ_SIZE @private = 4096;
// how often an exit is looked for when nothing else wakes the thread
const Duration REAP_POLL @private = 10 * time::MS;

<*
 A running program: `spawn` starts it, `next` waits for what it writes, `stop` ends a waiting `next` and the program
 from another thread, and `free` frees it once `next` returned false. Its memory is from the C heap, so any thread
 may free it.
*>
struct Child {
	bool raw_stdout;
	Mutex lock;
	bool stopping; // under lock
	Duration grace; // under lock: how long a stopped program may take to exit before it is killed
	bool[2] open; // standard output and error: not at their end yet
	DString[2] partial; // an unfinished line of each
	CInt pid @feat(!WIN32);
	CInt input @feat(!WIN32); // -1 once closed
	CInt[2] outputs @feat(!WIN32);
	CInt[2] stop_pipe @feat(!WIN32); // a byte written to [1] ends a wait
	Win32_HANDLE process @feat(WIN32);
	Win32_HANDLE input @feat(WIN32); // null once closed
	Win32_HANDLE[2] outputs @feat(WIN32); // overlapped named pipes
	Win32_OVERLAPPED[2] reads @feat(WIN32);
	bool[2] reading @feat(WIN32); // a read is in flight
	char[READ_SIZE][2] buffers @feat(WIN32);
	Win32_HANDLE stop_event @feat(WIN32);
}

macro Allocator heap() @private => &allocators::LIBC_ALLOCATOR;

<*
 Start `args[0]` with the arguments after it, in the folder `cwd` (the caller's when empty), with the caller's
 environment and `env`, entries such as "NAME=value" that add to it or replace a variable. Standard output comes as
 lines, or as read when `raw_stdout`; standard error always as lines. Fails with START_FAILED when the program cannot
 be started.
 @require args.len > 0
*>
fn Child*? spawn(String[] args, String cwd, String[] env, bool raw_stdout) {
	Child* self = alloc::new(heap(), Child, { .raw_stdout = raw_stdout, .open = { true, true } });
	self.lock.init()!!;
	foreach (&p : self.partial) p.init(heap());
	if (catch err = native_spawn(self, args, cwd, env)) {
		free_memory(self);
		return err~;
	}
	return self;
}

<*
 Wait until the program wrote or exited and append that to `out`; texts are from the C heap (`free_outputs`). Returns
 false once the program exited, after appending EXITED, or once `stop` was called.
*>
fn bool Child.next(&self, List{Output}* out) {
	$if env::WIN32:
		return windows_next(self, out);
	$else
		return posix_next(self, out);
	$endif
}

<* Write `bytes` to the program's standard input; fails with WRITE_FAILED once it is closed or the program ended. *>
fn void? Child.write(&self, char[] bytes) {
	$if env::WIN32:
		while (bytes.len) {
			Win32_DWORD written;
			if (!self.input || !write_file(self.input, bytes.ptr, (Win32_DWORD)bytes.len, &written, null)) {
				return WRITE_FAILED~;
			}
			bytes = bytes[written..];
		}
	$else
		while (bytes.len) {
			if (self.input < 0) return WRITE_FAILED~;
			sz n = libc::write(self.input, bytes.ptr, bytes.len);
			if (n < 0 && libc::errno() == EINTR) continue;
			if (n <= 0) return WRITE_FAILED~;
			bytes = bytes[n..];
		}
	$endif
}

<* Close the program's standard input, so it reads its end; the thread that writes calls it. *>
fn void Child.close_input(&self) {
	$if env::WIN32:
		if (self.input) win32::closeHandle(self.input);
		self.input = null;
	$else
		if (self.input >= 0) libc::close(self.input);
		self.input = -1;
	$endif
}

<*
 Make a waiting or later `next` return false; it then lets the program run for up to `grace` to exit on its own and
 kills it, with what it started, after that. Any thread may call it.
 @require (long)grace >= 0
*>
fn void Child.stop(&self, Duration grace) {
	self.lock.@in_lock() {
		self.stopping = true;
		self.grace = grace;
	};
	$if env::WIN32:
		(void)win32::setEvent(self.stop_event);
	$else
		char byte;
		(void)libc::write(self.stop_pipe[1], &byte, 1);
	$endif
}

<* Free the child once the thread that called `next` is done with it; the program has ended by then. *>
fn void Child.free(&self) {
	$if env::WIN32:
		close_handles(self);
	$else
		self.close_input();
		foreach (fd : self.outputs) if (fd >= 0) libc::close(fd);
		libc::close(self.stop_pipe[0]);
		libc::close(self.stop_pipe[1]);
	$endif
	free_memory(self);
}

<* Free the texts of `outputs` and empty it. *>
fn void free_outputs(List{Output}* outputs) {
	foreach (o : outputs) if (o.text.len) o.text.free(outputs.allocator);
	outputs.clear();
}

fn void free_memory(Child* self) @private {
	foreach (&p : self.partial) p.free();
	self.lock.destroy();
	alloc::free(heap(), self);
}

fn Duration grace_of(Child* self) @private {
	Duration grace;
	self.lock.@in_lock() {
		grace = self.grace;
	};
	return grace;
}

// Hand what stream `i` read to `out`: as it came for a raw standard output, else as the complete lines in it.
fn void take(Child* self, int i, char[] bytes, List{Output}* out) @private {
	OutputKind kind = i == 0 ? STDOUT : STDERR;
	if (i == 0 && self.raw_stdout) {
		if (bytes.len) out.push({ .kind = kind, .text = ((String)bytes).copy(out.allocator) });
		return;
	}
	DString* partial = &self.partial[i];
	partial.append((String)bytes);
	while (true) {
		sz? at = partial.str_view().index_of_char('\n');
		if (catch at) break;
		String line = partial.str_view()[:at];
		if (line.len && line[^1] == '\r') line = line[:^1];
		out.push({ .kind = kind, .text = line.copy(out.allocator) });
		partial.delete(0, at + 1);
	}
}

// Stream `i` reached its end: hand its unfinished line on.
fn void end_stream(Child* self, int i, List{Output}* out) @private {
	self.open[i] = false;
	DString* partial = &self.partial[i];
	if (partial.len()) out.push({ .kind = i == 0 ? STDOUT : STDERR, .text = partial.str_view().copy(out.allocator) });
	partial.clear();
}

// Environment entries for a program: those of `current` whose names `added` does not set, then `added`, all in the
// temp allocator.
fn List{String} merged_env(String[] current, String[] added) @private {
	List{String} merged;
	merged.tinit();
	foreach (entry : current) {
		bool replaced;
		foreach (a : added) if (same_name(entry, a)) replaced = true;
		if (!replaced) merged.push(entry);
	}
	merged.push_all(added);
	return merged;
}

fn bool same_name(String a, String b) @private {
	String name_a = env_name(a);
	String name_b = env_name(b);
	// Windows' names ignore case
	return env::WIN32 ? name_a.compare_to_ignore_case(name_b) == 0 : name_a == name_b;
}

// The name of "NAME=value"; Windows keeps entries such as "=C:=C:\dir", whose name starts with '='.
fn String env_name(String entry) @private {
	sz? at = entry.len > 1 ? entry[1..].index_of_char('=') : NOT_FOUND~;
	if (catch at) return entry;
	return entry[:at + 1];
}

// posix_spawn (spawn.h) and poll (poll.h).
module qbui::childproc @feat(!WIN32);
import qbui::logging, std::os::posix, std::net::os, std::thread, std::time, std::collections::list, libc;

const short SPAWN_SETPGROUP @private = 0x02;
const short SPAWN_SETSIGDEF @private = 0x04;
const CInt SIGKILL @private = 9;
const CInt F_SETFD @private = 2;
const CInt FD_CLOEXEC @private = 1;
const libc::SignalFunction SIG_IGN @private = (libc::SignalFunction)(iptr)1;

extern fn CInt posix_spawn_file_actions_addchdir_np(Posix_spawn_file_actions_t* actions, ZString path);
extern fn CInt posix_spawnattr_init(Posix_spawnattr_t* attr);
extern fn CInt posix_spawnattr_destroy(Posix_spawnattr_t* attr);
extern fn CInt posix_spawnattr_setflags(Posix_spawnattr_t* attr, short flags);
extern fn CInt posix_spawnattr_setpgroup(Posix_spawnattr_t* attr, CInt pgroup);
extern fn CInt posix_spawnattr_setsigdefault(Posix_spawnattr_t* attr, Sigset_t* signals);
extern fn CInt sigaddset(Sigset_t* set, CInt signal);
extern fn CInt fcntl(CInt fd, CInt cmd, ...);

fn void? native_spawn(Child* self, String[] args, String cwd, String[] env) @private {
	CInt[2][3] pipes = { { -1, -1 }, { -1, -1 }, { -1, -1 } }; // standard input, output, error
	foreach (&p : pipes) {
		if (posix::pipe(p) != 0) {
			close_pipes(&pipes);
			return START_FAILED~;
		}
		fcntl((*p)[0], F_SETFD, FD_CLOEXEC);
		fcntl((*p)[1], F_SETFD, FD_CLOEXEC);
	}
	if (posix::pipe(&self.stop_pipe) != 0) {
		close_pipes(&pipes);
		return START_FAILED~;
	}

	CInt err = start(self, args, cwd, env, &pipes);
	libc::close(pipes[0][0]);
	libc::close(pipes[1][1]);
	libc::close(pipes[2][1]);
	self.input = pipes[0][1];
	self.outputs = { pipes[1][0], pipes[2][0] };
	if (err) {
		logging::error("cannot start %s: error %d", args[0], err);
		self.close_input();
		foreach (fd : self.outputs) libc::close(fd);
		libc::close(self.stop_pipe[0]);
		libc::close(self.stop_pipe[1]);
		return START_FAILED~;
	}
	// a write to a program that ended fails instead of ending the app; `start` gives the program the default back
	libc::signal(libc::SIGPIPE, SIG_IGN);
}

// posix_spawnp with the pipes as the program's standard streams, in a process group of its own so that `stop` ends
// what it started too. Returns 0 or the error.
fn CInt start(Child* self, String[] args, String cwd, String[] env, CInt[2][3]* pipes) @private {
	Posix_spawn_file_actions_t actions;
	posix::spawn_file_actions_init(&actions);
	defer posix::spawn_file_actions_destroy(&actions);
	Posix_spawnattr_t attr;
	posix_spawnattr_init(&attr);
	defer posix_spawnattr_destroy(&attr);
	Sigset_t defaults;
	libc::sigemptyset(&defaults);
	sigaddset(&defaults, libc::SIGPIPE);
	posix_spawnattr_setflags(&attr, SPAWN_SETPGROUP | SPAWN_SETSIGDEF);
	posix_spawnattr_setpgroup(&attr, 0);
	posix_spawnattr_setsigdefault(&attr, &defaults);
	for (CInt i = 0; i < 3; i++) posix::spawn_file_actions_adddup2(&actions, (*pipes)[i][i == 0 ? 0 : 1], i);

	@pool() {
		if (cwd.len) posix_spawn_file_actions_addchdir_np(&actions, cwd.zstr_tcopy());
		ZString* argv = mem::talloc_array(ZString, args.len + 1);
		foreach (i, a : args) argv[i] = a.zstr_tcopy();
		argv[args.len] = null;
		ZString* envp = posix::environ;
		if (env.len) {
			List{String} current;
			current.tinit();
			for (ZString* e = posix::environ; *e; e++) current.push(e.str_view());
			List{String} merged = merged_env(current.array_view(), env);
			envp = mem::talloc_array(ZString, merged.len() + 1);
			foreach (i, e : merged) envp[i] = e.zstr_tcopy();
			envp[merged.len()] = null;
		}
		return posix::spawnp(&self.pid, argv[0], &actions, &attr, argv, envp);
	};
}

fn void close_pipes(CInt[2][3]* pipes) @private {
	foreach (p : *pipes) foreach (fd : p) if (fd >= 0) libc::close(fd);
}

fn bool posix_next(Child* self, List{Output}* out) @private {
	while (true) {
		Posix_pollfd[3] fds;
		fds[0] = { self.stop_pipe[0], os::POLLIN, 0 };
		for (int i = 0; i < 2; i++) fds[i + 1] = { self.open[i] ? self.outputs[i] : -1, os::POLLIN, 0 };
		bool streaming = self.open[0] || self.open[1];
		// once both streams ended the program is about to exit: look for that every REAP_POLL
		// an interrupted poll leaves every revents 0 and goes round again
		os::poll(&fds, 3, streaming ? -1 : (CInt)REAP_POLL.to_ms());
		if (fds[0].revents) {
			end_stopped(self);
			return false;
		}

		for (int i = 0; i < 2; i++) {
			if (!self.open[i] || !fds[i + 1].revents) continue;
			char[READ_SIZE] buffer;
			sz got = libc::read(self.outputs[i], &buffer, buffer.len);
			if (got > 0) {
				take(self, i, buffer[:got], out);
			} else if (got == 0 || libc::errno() != EINTR) {
				end_stream(self, i, out);
			}
		}
		if (!self.open[0] && !self.open[1]) {
			CInt status;
			if (posix::waitpid(self.pid, &status, posix::WNOHANG) == self.pid) {
				self.pid = 0;
				out.push({ .kind = EXITED, .exit_code = exit_code_of(status) });
				return false;
			}
		}
		if (out.len()) return true;
	}
}

fn int exit_code_of(CInt status) @private => posix::wIFEXITED(status) ? posix::wEXITSTATUS(status) : KILLED;

// After `stop`: stop reading, give the program its grace to exit, then kill its process group, and reap it.
fn void end_stopped(Child* self) @private {
	if (!self.pid) return;
	foreach (i, &fd : self.outputs) {
		if (self.open[i]) libc::close(*fd);
		*fd = -1;
		self.open[i] = false;
	}
	// the grace is read again each time, so a later stop without grace kills at once
	for (Duration waited; waited < grace_of(self); waited += REAP_POLL) {
		CInt status;
		if (posix::waitpid(self.pid, &status, posix::WNOHANG) == self.pid) {
			self.pid = 0;
			return;
		}
		thread::sleep(REAP_POLL);
	}
	if (posix::kill(-self.pid, SIGKILL) != 0) posix::kill(self.pid, SIGKILL);
	CInt status;
	posix::waitpid(self.pid, &status, 0);
	self.pid = 0;
}

// CreateProcessW with overlapped named pipes for the output, so one thread waits for both streams and `stop`.
module qbui::childproc @feat(WIN32);
import qbui::logging, std::os::win32, std::time, std::collections::list;

const Win32_DWORD ERROR_OPERATION_ABORTED @private = 995;

extern fn Win32_BOOL write_file(
	Win32_HANDLE file,
	void* buffer,
	Win32_DWORD size,
	Win32_DWORD* written,
	Win32_OVERLAPPED* overlapped
) @cname("WriteFile");
extern fn Win32_BOOL cancel_io(Win32_HANDLE file) @cname("CancelIo");
extern fn Char16* get_environment_strings() @cname("GetEnvironmentStringsW");
extern fn Win32_BOOL free_environment_strings(Char16* block) @cname("FreeEnvironmentStringsW");

int pipe_count @private;

fn void? native_spawn(Child* self, String[] args, String cwd, String[] env) @private {
	Win32_SECURITY_ATTRIBUTES inherited = { Win32_SECURITY_ATTRIBUTES::size, null, 1 };
	Win32_HANDLE[3] child_ends; // the program's standard input, output and error
	defer foreach (h : child_ends) if (h) win32::closeHandle(h);
	defer catch close_handles(self);
	self.stop_event = win32::createEventA(null, 1, 0, null);
	if (!self.stop_event) return START_FAILED~;
	if (!win32::createPipe(&child_ends[0], &self.input, &inherited, 0)) return START_FAILED~;
	win32::setHandleInformation(self.input, win32::HANDLE_FLAG_INHERIT, 0);
	for (int i = 0; i < 2; i++) {
		@pool() {
			Win32_LPCSTR name = (Win32_LPCSTR)string::tformat(
				`\\.\pipe\qbui.%d.%d`,
				win32::getCurrentProcessId(),
				pipe_count++
			)
				.zstr_tcopy();
			self.outputs[i] = win32::createNamedPipeA(
				name,
				win32::PIPE_ACCESS_INBOUND | win32::FILE_FLAG_OVERLAPPED,
				win32::PIPE_TYPE_BYTE | win32::PIPE_WAIT,
				1,
				READ_SIZE,
				READ_SIZE,
				0,
				null
			);
			if (self.outputs[i] == win32::INVALID_HANDLE_VALUE) {
				self.outputs[i] = null;
				return START_FAILED~;
			}
			child_ends[i + 1] = win32::createFileA(
				name,
				win32::GENERIC_WRITE,
				0,
				&inherited,
				win32::OPEN_EXISTING,
				win32::FILE_ATTRIBUTE_NORMAL,
				null
			);
		};
		if (child_ends[i + 1] == win32::INVALID_HANDLE_VALUE) {
			child_ends[i + 1] = null;
			return START_FAILED~;
		}
		self.reads[i].hEvent = win32::createEventA(null, 1, 0, null);
		if (!self.reads[i].hEvent) return START_FAILED~;
	}

	Win32_STARTUPINFOW info = {
		.cb = Win32_STARTUPINFOW::size,
		.dwFlags = win32::STARTF_USESTDHANDLES,
		.hStdInput = child_ends[0],
		.hStdOutput = child_ends[1],
		.hStdError = child_ends[2],
	};
	Win32_PROCESS_INFORMATION started;
	@pool() {
		WString command = command_line(args).to_temp_wstring()!;
		WString folder = cwd.len ? cwd.to_temp_wstring()! : null;
		WString block = env.len ? env_block(env).to_temp_wstring()! : null;
		Win32_DWORD flags = win32::CREATE_UNICODE_ENVIRONMENT | win32::CREATE_NO_WINDOW;
		if (!win32::createProcessW(null, command, null, null, 1, flags, block, folder, &info, &started)) {
			logging::error("cannot start %s: error %d", args[0], win32::getLastError());
			return START_FAILED~;
		}
	};
	win32::closeHandle(started.hThread);
	self.process = started.hProcess;
}

fn void close_handles(Child* self) @private {
	self.close_input();
	foreach (h : self.outputs) if (h) win32::closeHandle(h);
	foreach (o : self.reads) if (o.hEvent) win32::closeHandle(o.hEvent);
	if (self.process) win32::closeHandle(self.process);
	if (self.stop_event) win32::closeHandle(self.stop_event);
	self.outputs = { };
	self.process = null;
	self.stop_event = null;
	foreach (&o : self.reads) o.hEvent = null;
}

// The command line of `args` in the temp allocator, quoted as the C runtime's parser reads it back.
fn String command_line(String[] args) @private {
	DString line;
	line.tinit();
	foreach (i, arg : args) {
		if (i) line.append(' ');
		if (arg.len && !arg.contains_char(' ') && !arg.contains_char('\t') && !arg.contains_char('"')) {
			line.append(arg);
			continue;
		}
		line.append('"');
		sz backslashes;
		foreach (c : arg) {
			if (c == '\\') {
				backslashes++;
				continue;
			}
			// backslashes before a quote are doubled, and the quote escaped
			for (sz b = 0; b < (c == '"' ? backslashes * 2 + 1 : backslashes); b++) line.append('\\');
			line.append(c);
			backslashes = 0;
		}
		for (sz b = 0; b < backslashes * 2; b++) line.append('\\');
		line.append('"');
	}
	return line.str_view();
}

// The environment block for CreateProcessW, NUL-separated and NUL-ended, in the temp allocator.
fn String env_block(String[] added) @private {
	List{String} current;
	current.tinit();
	Char16* block = get_environment_strings();
	for (Char16* p = block; p && *p;) {
		sz len;
		while (p[len]) len++;
		if (try entry = string::from_utf16(tmem, p[:len])) current.push(entry);
		p += len + 1;
	}
	if (block) free_environment_strings(block);

	DString out;
	out.tinit();
	foreach (e : merged_env(current.array_view(), added)) {
		out.append(e);
		out.append('\0');
	}
	out.append('\0');
	return out.str_view();
}

fn bool windows_next(Child* self, List{Output}* out) @private {
	while (true) {
		for (int i = 0; i < 2; i++) if (self.open[i] && !self.reading[i]) start_read(self, i, out);
		Win32_HANDLE[3] waits = { self.stop_event, null, null };
		int[3] stream_of = { -1, -1, -1 };
		Win32_DWORD count = 1;
		for (int i = 0; i < 2; i++) {
			if (!self.reading[i]) continue;
			stream_of[count] = i;
			waits[count++] = self.reads[i].hEvent;
		}
		if (count == 1 && !self.open[0] && !self.open[1]) waits[count++] = self.process;

		Win32_DWORD got = win32::waitForMultipleObjects(count, &waits, 0, win32::INFINITE);
		if (got == 0) {
			end_stopped(self);
			return false;
		}
		if (got >= count) continue;
		int i = stream_of[got];
		if (i < 0) {
			Win32_DWORD code;
			bool known = win32::getExitCodeProcess(self.process, &code) != 0;
			out.push({ .kind = EXITED, .exit_code = known ? (int)code : KILLED });
			return false;
		}
		Win32_DWORD n;
		self.reading[i] = false;
		if (win32::getOverlappedResult(self.outputs[i], &self.reads[i], &n, 0) && n) {
			take(self, i, self.buffers[i][:n], out);
		} else if (win32::getLastError() != win32::ERROR_IO_PENDING) {
			end_stream(self, i, out);
		}
		if (out.len()) return true;
	}
}

// Start reading stream `i`; its event is set when the read is done, or the stream ends here if it cannot read.
fn void start_read(Child* self, int i, List{Output}* out) @private {
	Win32_HANDLE event = self.reads[i].hEvent;
	self.reads[i] = { .hEvent = event };
	// with an overlapped handle a read that finishes at once still sets the event, so it is waited for the same way
	if (win32::readFile(
		self.outputs[i],
		&self.buffers[i],
		READ_SIZE,
		null,
		&self.reads[i]
	) || win32::getLastError() == win32::ERROR_IO_PENDING) {
		self.reading[i] = true;
		return;
	}
	end_stream(self, i, out);
}

// After `stop`: cancel the reads, give the program its grace to exit, then end it.
fn void end_stopped(Child* self) @private {
	for (int i = 0; i < 2; i++) {
		if (self.reading[i]) {
			Win32_DWORD n;
			cancel_io(self.outputs[i]);
			win32::getOverlappedResult(self.outputs[i], &self.reads[i], &n, 1);
			self.reading[i] = false;
		}
		self.open[i] = false;
	}
	// the grace is read again each time, so a later stop without grace kills at once
	for (Duration waited; waited < grace_of(self); waited += REAP_POLL) {
		if (win32::waitForSingleObject(self.process, (Win32_DWORD)REAP_POLL.to_ms()) == win32::WAIT_OBJECT_0) return;
	}
	win32::terminateProcess(self.process, 1);
	win32::waitForSingleObject(self.process, win32::INFINITE);
}
