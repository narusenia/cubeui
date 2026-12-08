// Child processes: each runs a Child on a thread of its own, which waits for what the program writes and for its exit;
// the App hands each line, and the exit, to a method of the entity that started it, one message each, at the next
// frame.
module qbui;
import qbui::entity, qbui::childproc, qbui::logging, std::thread, std::time, std::collections::list, std::core::mem::allocators;

<* What a program did: wrote a line to STDOUT or STDERR, or EXITED. *>
alias ProcessOutputKind = childproc::OutputKind;

<* The exit code of a program ended by a signal or by `end_process`. *>
const int PROCESS_KILLED = childproc::KILLED;

<* Names a running program for `write_process` and `end_process`; 0 is none. *>
typedef ProcessId = ulong;

<*
 A program to run: `args` is the program, found on the PATH unless it is a path, and its arguments; `cwd` the folder
 it runs in, the app's when empty; `env` entries such as "NAME=value" that add to the app's environment or replace a
 variable of it. Standard output comes as lines, or as read when `raw_stdout` (for a protocol such as a language
 server's); standard error always comes as lines.
*>
struct Command {
	String[] args;
	String cwd;
	String[] env;
	bool raw_stdout;
}

<*
 One output of a program, as the method that runs it gets it: which program, its `kind`, and `text`, a line without
 its line break (or a raw chunk of standard output), or for EXITED the `exit_code`, which is PROCESS_KILLED when a
 signal ended it. Its text lives until the method returns.
*>
struct ProcessOutput {
	ProcessId id;
	ProcessOutputKind kind;
	String text;
	int exit_code;
}

<* A running program: its child, the thread that waits on it, and the method that gets its output. *>
struct ChildProcess {
	ProcessId id;
	App* app;
	childproc::Child* child;
	Thread thread;
	EventHandler handler; // its method is in the App's allocator
	List{childproc::Output} pending; // read, not yet queued; under App.task_lock; in the C heap, as the child's are
	bool ended; // end_process was called or its entity released: nothing more is delivered
	bool finished; // under App.task_lock: the thread is done and can be joined at once
}

<*
 Start `command` for `handler`, whose method is in the App's allocator; `Handle.run_process` calls it. Fails, after
 logging why, when the program cannot be started or no thread can; the method is then freed.
 @require command.args.len > 0 : "no program to run"
*>
fn ProcessId? App.add_process(&self, Command command, EventHandler handler) {
	childproc::Child*? child = childproc::spawn(command.args, command.cwd, command.env, command.raw_stdout);
	if (catch err = child) {
		logging::error("cannot run %s: %s", command.args[0], err);
		alloc::free(self.allocator, handler.method);
		return err~;
	}

	ChildProcess* p = alloc::new(
		self.allocator,
		ChildProcess,
		{ .id = ++self.last_process, .app = self, .child = child, .handler = handler }
	);
	p.pending.init(&allocators::LIBC_ALLOCATOR);
	if (catch err = p.thread.create(&process_thread, p)) {
		logging::error("cannot start the thread reading %s: %s", command.args[0], err);
		child.stop((Duration)0);
		while (child.next(&p.pending)) childproc::free_outputs(&p.pending);
		child.free();
		childproc::free_outputs(&p.pending);
		p.pending.free();
		alloc::free(self.allocator, handler.method);
		alloc::free(self.allocator, p);
		return err~;
	}
	self.processes.push(p);
	return p.id;
}

// Wait for output and hand it to the App until the program exits or is stopped.
fn int process_thread(void* arg) @private {
	ChildProcess* p = arg;
	List{childproc::Output} found;
	found.init(&allocators::LIBC_ALLOCATOR);
	bool more = true;
	while (more) {
		more = p.child.next(&found);
		p.app.task_lock.@in_lock() {
			p.pending.add_all(&found);
			if (!more) p.finished = true;
			if (p.app.platform) p.app.platform.wake();
		};
		found.clear(); // the texts now belong to pending
	}
	found.free();
	return 0;
}

<*
 Write `bytes` to the standard input of the program `id`. A write waits while the program does not read and its pipe
 is full. Fails with childproc::WRITE_FAILED when the program ended, its input was closed or `id` names none.
*>
fn void? App.write_process(&self, ProcessId id, char[] bytes) {
	ChildProcess* p = find_process(self, id) ?? null;
	if (!p) return childproc::WRITE_FAILED~;
	return p.child.write(bytes);
}

<* Close the standard input of the program `id`, which then reads its end; one that ended is ignored. *>
fn void App.close_process_input(&self, ProcessId id) {
	if (try p = find_process(self, id)) p.child.close_input();
}

<*
 End the program `id`: close its standard input, drop what it wrote that was not delivered, deliver nothing more, and
 kill it, with the programs it started, once `grace` passed without it exiting. Returns at once; a thread of the
 program's waits for the grace. One already ended is ignored.
 @require (long)grace >= 0
*>
fn void App.end_process(&self, ProcessId id, Duration grace = (Duration)0) {
	ChildProcess*? p = find_process(self, id);
	if (catch p) return;
	end_delivery(self, p, grace);
}

<*
 Run `command` for the entity of this context, as `entity::current{T}(cx).run_process(cx, ...)` does:
 `self.build = cx.run_process({ .args = { "c3ro", "build" }, .cwd = root }, &Workspace.build_output)!`.
 @require self.app.entities.slots[self.entity].value.type == $Typefrom($Typeof(method)::params[0].type.inner)::typeid : "the method is not of this context's entity"
*>
macro ProcessId? Cx.run_process(&self, Command command, method) {
	entity::Handle{$Typefrom($Typeof(method)::params[0].type.inner)} me = entity::current(self);
	return me.run_process(self, command, method);
}

<* Write `bytes` to the standard input of the program `id`; see `App.write_process`. *>
fn void? Cx.write_process(&self, ProcessId id, char[] bytes) => self.app.write_process(id, bytes);

<* Close the standard input of the program `id`. *>
fn void Cx.close_process_input(&self, ProcessId id) => self.app.close_process_input(id);

<*
 End the program `id`, killing it once `grace` passed without it exiting; see `App.end_process`.
 @require (long)grace >= 0
*>
fn void Cx.end_process(&self, ProcessId id, Duration grace = (Duration)0) => self.app.end_process(id, grace);

fn ChildProcess*? find_process(App* self, ProcessId id) @private {
	foreach (p : self.processes) if (p.id == id && !p.ended) return p;
	return NOT_FOUND~;
}

fn bool has_entity(App* self, ChildProcess* p) @private {
	EventHandler* h = &p.handler;
	return @ok(self.entities.slot(h.index, h.generation, h.type));
}

// Whether a running program's entity was released, so a frame ends it.
fn bool released_process(App* self) @private {
	foreach (p : self.processes) if (!p.ended && !has_entity(self, p)) return true;
	return false;
}

fn void end_delivery(App* self, ChildProcess* p, Duration grace) @private {
	p.ended = true;
	p.child.close_input();
	p.child.stop(grace);
	self.task_lock.@in_lock() {
		childproc::free_outputs(&p.pending);
	};
}

fn void free_process(App* self, ChildProcess* p) @private {
	(void)p.thread.join();
	p.child.free();
	childproc::free_outputs(&p.pending);
	p.pending.free();
	alloc::free(self.allocator, p.handler.method);
	alloc::free(self.allocator, p);
}

<* Kill every program, then join their threads; part of `App.free`. *>
fn void end_processes(App* self) @private {
	foreach (p : self.processes) p.child.stop((Duration)0);
	foreach (p : self.processes) free_process(self, p);
	self.processes.free();
}

<*
 Whether a program wrote or exited and that waits for the next frame, its entity was released, or an ended one can be
 freed.
*>
fn bool process_pending(App* self) @private {
	bool pending = released_process(self);
	self.task_lock.@in_lock() {
		foreach (p : self.processes) if (p.pending.len() || p.finished) pending = true;
	};
	return pending;
}

<*
 Queue a message for each output of the programs, end those whose entity was released, and free those whose thread
 is done.
*>
fn void collect_processes(App* self) @private {
	foreach (p : self.processes) if (!p.ended && !has_entity(self, p)) end_delivery(self, p, (Duration)0);
	@pool() {
		List{ChildProcess*} done;
		done.tinit();
		self.task_lock.@in_lock() {
			foreach (p : self.processes) {
				foreach (o : p.pending) {
					ProcessOutput output = {
						.id = p.id,
						.kind = o.kind,
						.text = o.text.copy(&self.message_arena),
						.exit_code = o.exit_code,
					};
					self.messages.push(p.handler.envelope(&self.message_arena, &output));
				}
				childproc::free_outputs(&p.pending);
				if (p.finished) done.push(p);
			}
		};
		// after the lock: joining waits for the thread, which takes it to report
		foreach (p : done) {
			self.processes.remove_first_item(p);
			free_process(self, p);
		}
	};
}
